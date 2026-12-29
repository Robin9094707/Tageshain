import SwiftUI
import TageshainCore

/// Proportionaler Kreis der gesamten Stunde, beginnend oben und im Uhrzeigersinn.
/// Griffe zwischen den Abschnitten verschieben die Grenze minutengenau.
struct TherapyRing: View {
    @Binding var segments: [TherapySegment]
    let duration: Int
    var start: TimeOfDay?
    var isInteractive = true
    var selection: Binding<UUID?> = .constant(nil)
    /// Tatsächliche Längen in Minuten (Live-Modus). Ohne Angabe gelten die geplanten Minuten.
    var lengths: [Double]?
    /// Verstrichene Minuten im Live-Modus. Die Mitte bleibt dann frei für den Countdown.
    var progress: Double?
    @State private var dragged: Int?
    @Environment(\.theme) private var theme

    private struct Item: Identifiable {
        let id: UUID, segment: TherapySegment, start: Double, end: Double
    }

    private var items: [Item] {
        var cursor = 0.0
        return segments.enumerated().map { i, s in
            let from = cursor
            cursor += max(0, lengths?[i] ?? Double(s.minutes))
            return Item(id: s.id, segment: s, start: from, end: cursor)
        }
    }

    var body: some View {
        let items = items
        let total = items.last?.end ?? 0
        let scale = max(Double(duration), total, 1)
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let width = size * 0.15
            let radius = size / 2 - 22 - width / 2
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            ZStack {
                Circle().stroke(Color.primary.opacity(0.07), lineWidth: width).frame(width: radius * 2, height: radius * 2)
                scaleMarks(scale: scale, radius: radius + width / 2, center: center)
                if let progress {
                    arcs(items, scale, radius, width, center).opacity(0.25)
                    arcs(items, scale, radius, width, center)
                        .mask { Circle().trim(from: min(progress / scale, 1), to: 1).stroke(lineWidth: width * 1.3).rotationEffect(.degrees(-90)).frame(width: radius * 2, height: radius * 2) }
                        .allowsHitTesting(false).accessibilityHidden(true)
                    hand(min(progress / scale, 1), radius, center, length: width * 1.25).accessibilityHidden(true)
                } else {
                    arcs(items, scale, radius, width, center)
                    middle(items, total).frame(width: (radius - width / 2) * 1.6)
                }
                if isInteractive { handles(items, total, scale, radius, width, center) }
            }
            // Feste Größe, damit der Kreis auch ohne Abschnitte in der Mitte bleibt.
            .frame(width: geo.size.width, height: geo.size.height)
            .coordinateSpace(.named("ring"))
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(dragged == nil ? theme.animation : nil, value: segments)
        .animation(theme.animation, value: selection.wrappedValue)
    }

    // MARK: Teile

    private func arcs(_ items: [Item], _ scale: Double, _ radius: Double, _ width: Double, _ center: CGPoint) -> some View {
        ZStack {
            ForEach(items) { item in
                if item.end > item.start {
                    let isSelected = selection.wrappedValue == item.id
                    let shape = RingSegment(start: item.start / scale, end: item.end / scale, width: isSelected ? width * 1.14 : width)
                    let color = Color(hex: item.segment.colorHex)
                    ZStack {
                        shape.fill(color)
                        shape.stroke(color, style: .init(lineWidth: shape.corner * 2, lineJoin: .round))
                    }
                    .frame(width: radius * 2, height: radius * 2)
                    .contentShape(shape)
                    .opacity(selection.wrappedValue == nil || isSelected ? 1 : 0.45)
                    .onTapGesture {
                        guard isInteractive else { return }
                        selection.wrappedValue = isSelected ? nil : item.id
                        Haptics.play(.selection)
                    }
                    .accessibilityElement().accessibilityLabel("\(item.segment.name), \(Int((item.end - item.start).rounded())) Minuten")
                    if (item.end - item.start) / scale * 2 * .pi * radius > width * 0.8 {
                        Image(systemName: item.segment.symbol).font(.system(size: width * 0.38, weight: .semibold)).foregroundStyle(.white)
                            .position(point((item.start + item.end) / 2 / scale, radius, center)).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
            }
        }
    }

    /// Minutenstriche und Zahlen außen, damit sich die Einteilung wie auf einer Uhr ablesen lässt.
    private func scaleMarks(scale: Double, radius: Double, center: CGPoint) -> some View {
        let label = [5.0, 10, 15, 30, 60, 120].first { scale / $0 <= 6.5 } ?? 240
        let tick = label / 5
        return Canvas { context, _ in
            for i in 0..<Int((scale / tick).rounded(.up)) {
                let minute = Double(i) * tick, fraction = minute / scale
                if i.isMultiple(of: 5) {
                    // Zu nah an der Null würde sich die letzte Zahl mit ihr überlagern.
                    if i > 0, 1 - fraction < 0.05 { continue }
                    context.draw(Text(verbatim: "\(Int(minute))").font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(.secondary), at: point(fraction, radius + 13, center))
                } else {
                    var line = Path()
                    line.move(to: point(fraction, radius + 7, center))
                    line.addLine(to: point(fraction, radius + 11, center))
                    context.stroke(line, with: .color(.secondary.opacity(0.45)), style: .init(lineWidth: 1.5, lineCap: .round))
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private func handles(_ items: [Item], _ total: Double, _ scale: Double, _ radius: Double, _ width: Double, _ center: CGPoint) -> some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
            // Das Ende der letzten Etappe braucht nur einen Griff, solange noch Zeit frei ist.
            if i < items.count - 1 || total < Double(duration) || dragged == i {
                handle(item.end / scale, radius, center, isActive: dragged == i)
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("ring")).onChanged { g in
                        dragged = i
                        let current = item.end / scale
                        var f = atan2(g.location.x - center.x, center.y - g.location.y) / (2 * .pi)
                        if f < 0 { f += 1 }
                        // Kein Sprung über den Nullpunkt.
                        if f - current > 0.5 { f = 0 } else if current - f > 0.5 { f = 1 }
                        move(i, to: Int((f * scale).rounded()))
                    }.onEnded { _ in dragged = nil })
                    .accessibilityElement().accessibilityLabel("Ende von \(item.segment.name)").accessibilityValue("\(item.segment.minutes) Minuten")
                    .accessibilityAdjustableAction { move(i, to: Int(item.end) + ($0 == .increment ? 1 : -1)) }
            }
        }
    }

    private func move(_ index: Int, to minute: Int) {
        let moved = TherapyLayout.movingBoundary(segments, after: index, to: minute, duration: duration)
        if moved != segments { segments = moved; Haptics.play(.selection) }
    }

    /// Zeiger der laufenden Stunde.
    private func hand(_ fraction: Double, _ radius: Double, _ center: CGPoint, length: Double) -> some View {
        Capsule().fill(.primary).frame(width: 6, height: length).rotationEffect(.degrees(fraction * 360)).position(point(fraction, radius, center))
    }

    /// Runder Griff mit zwei Rillen, quer zur Ziehrichtung.
    private func handle(_ fraction: Double, _ radius: Double, _ center: CGPoint, isActive: Bool) -> some View {
        Circle().fill(.white).shadow(color: .black.opacity(0.35), radius: 3, y: 1)
            .overlay { HStack(spacing: 3) { ForEach(0..<2, id: \.self) { _ in Capsule().fill(.black.opacity(0.35)).frame(width: 2, height: 10) } }.rotationEffect(.degrees(fraction * 360)) }
            .frame(width: 28, height: 28).scaleEffect(isActive ? 1.25 : 1)
            .frame(width: 44, height: 44).contentShape(.circle)
            .position(point(fraction, radius, center))
    }

    @ViewBuilder
    private func middle(_ items: [Item], _ total: Double) -> some View {
        VStack(spacing: 3) {
            if let i = dragged, items.indices.contains(i) {
                Text(verbatim: clock(items[i].end)).font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                Text(verbatim: "\(items[i].segment.name): \(items[i].segment.minutes) Min.").font(.footnote.weight(.medium)).foregroundStyle(Color(hex: items[i].segment.colorHex))
                if items.indices.contains(i + 1) { Text(verbatim: "\(items[i + 1].segment.name): \(items[i + 1].segment.minutes) Min.").font(.footnote.weight(.medium)).foregroundStyle(Color(hex: items[i + 1].segment.colorHex)) }
            } else if let item = items.first(where: { $0.id == selection.wrappedValue }) {
                Image(systemName: item.segment.symbol).font(.title3).foregroundStyle(Color(hex: item.segment.colorHex))
                Text(verbatim: item.segment.name).font(.headline).multilineTextAlignment(.center)
                Text(verbatim: "\(item.segment.minutes) Min.").font(.title2.bold()).fontDesign(.rounded).monospacedDigit()
                Text(verbatim: "\(clock(item.start))–\(clock(item.end))").font(.footnote).foregroundStyle(.secondary).monospacedDigit()
            } else {
                Text(verbatim: "\(duration)").font(.system(size: 46, weight: .bold, design: .rounded))
                Text("Minuten").font(.subheadline).foregroundStyle(.secondary)
                let free = duration - Int(total)
                if free > 0 { Text("\(free) frei").font(.footnote.weight(.semibold)).foregroundStyle(theme.accent) } else if free < 0 { Text("\(-free) zu viel").font(.footnote.weight(.semibold)).foregroundStyle(.orange) } else if start != nil { Text(verbatim: "\(clock(0))–\(clock(total))").font(.footnote).foregroundStyle(.secondary).monospacedDigit() }
            }
        }
        .lineLimit(2).minimumScaleFactor(0.6).allowsHitTesting(false).accessibilityElement(children: .combine)
    }

    private func clock(_ offset: Double) -> String {
        guard let start else { return "\(Int(offset)) Min." }
        return TimeOfDay(minutes: (start.minutes + Int(offset)) % 1440).text
    }

    private func point(_ fraction: Double, _ radius: Double, _ center: CGPoint) -> CGPoint {
        let angle = fraction * 2 * .pi
        return CGPoint(x: center.x + sin(angle) * radius, y: center.y - cos(angle) * radius)
    }
}

/// Ringstück mit Platz für runde Ecken: Füllung plus gleichfarbige Kontur der Breite `corner * 2` ergibt die volle Form.
struct RingSegment: Shape {
    var start: Double
    var end: Double
    var width: Double
    var corner: Double { width * 0.14 }
    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, Double> {
        get { .init(.init(start, end), width) }
        set { start = newValue.first.first; end = newValue.first.second; width = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = rect.width / 2
        let inset = (corner + 1.5) / max(radius, 1)
        var from = start * 2 * .pi + inset, to = end * 2 * .pi - inset
        if to <= from { let middle = (start + end) * .pi; from = middle - 0.001; to = middle + 0.001 }
        var p = Path()
        p.addArc(center: center, radius: radius + width / 2 - corner, startAngle: .radians(from - .pi / 2), endAngle: .radians(to - .pi / 2), clockwise: false)
        p.addArc(center: center, radius: radius - width / 2 + corner, startAngle: .radians(to - .pi / 2), endAngle: .radians(from - .pi / 2), clockwise: true)
        p.closeSubpath()
        return p
    }
}

/// Übersicht der Abschnitte mit Uhrzeiten unter dem Kreis.
struct TherapyLegend: View {
    let segments: [TherapySegment]
    let start: TimeOfDay

    var body: some View {
        let offsets = TherapyLayout.offsets(segments)
        VStack(spacing: 10) {
            ForEach(Array(segments.enumerated()), id: \.element.id) { i, s in
                HStack(spacing: 12) {
                    SymbolBadge(symbol: s.symbol, color: Color(hex: s.colorHex))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: s.name).fontWeight(.medium)
                        Text(verbatim: "\(clock(offsets[i].start))–\(clock(offsets[i].end))").font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(verbatim: "\(s.minutes) Min.").foregroundStyle(.secondary)
                }.monospacedDigit().accessibilityElement(children: .combine)
            }
        }
    }

    private func clock(_ offset: Int) -> String { TimeOfDay(minutes: (start.minutes + offset) % 1440).text }
}
