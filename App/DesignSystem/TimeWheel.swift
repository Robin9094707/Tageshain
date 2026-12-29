import SwiftUI
import TageshainCore

/// Uhrzeit, während das Rad noch läuft. Nur wer sie wirklich braucht, wird dadurch neu gezeichnet.
@MainActor
@Observable
final class WheelTime {
    /// Fortlaufende Stunden ohne Sprung bei Mitternacht; Kommastellen folgen dem Finger.
    private(set) var hours: Double
    private(set) var time: TimeOfDay
    private(set) var isSpinning = false
    @ObservationIgnored private var hourPosition: Double
    @ObservationIgnored private var minutePosition: Double

    init(_ time: TimeOfDay) {
        self.time = time
        hourPosition = Double(time.minutes / 60)
        minutePosition = Double(time.minutes % 60)
        hours = Double(time.minutes) / 60
    }

    fileprivate func move(hour: Double? = nil, minute: Double? = nil) {
        if let hour { hourPosition = hour }
        if let minute { minutePosition = minute }
        let m = Self.wrap(minutePosition, 60)
        let new = hourPosition + min(m, 59) / 60
        if abs(new - hours) > 0.0005 { hours = new }
        let shown = TimeOfDay(Int(Self.wrap(hourPosition.rounded(), 24)), Int(Self.wrap(minutePosition.rounded(), 60)))
        if shown != time { time = shown }
    }

    fileprivate func spin(_ value: Bool) { if isSpinning != value { isSpinning = value } }

    static func wrap(_ value: Double, _ count: Double) -> Double {
        let r = value.truncatingRemainder(dividingBy: count)
        return r < 0 ? r + count : r
    }
}

/// Zwei endlose Räder für Stunden und Minuten, die ihre Stellung laufend melden.
struct TimeWheel: View {
    let wheel: WheelTime
    let onSettle: (TimeOfDay) -> Void

    var body: some View {
        HStack(spacing: 0) {
            WheelColumn(title: "Stunde", unit: "Uhr", count: 24, start: wheel.time.minutes / 60, move: { wheel.move(hour: $0) }, phase: phase)
            Text(verbatim: ":").font(.system(size: 28, weight: .semibold, design: .rounded)).foregroundStyle(.secondary).accessibilityHidden(true)
            WheelColumn(title: "Minute", unit: "Minuten", count: 60, start: wheel.time.minutes % 60, move: { wheel.move(minute: $0) }, phase: phase)
        }
        .frame(maxWidth: 260).frame(height: WheelColumn.row * 5)
        .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.tint.opacity(0.13)).frame(height: WheelColumn.row + 4) }
        .frame(maxWidth: .infinity)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func phase(_ isMoving: Bool) {
        wheel.spin(isMoving)
        if !isMoving { onSettle(wheel.time) }
    }
}

/// Rastet auf ganzen Zeilen ein und lässt das Rad nach einem Schwung zügig auslaufen.
private struct WheelSnap: ScrollTargetBehavior {
    let row: Double
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let start = context.originalTarget.rect.minY
        let distance = min(max((target.rect.minY - start) * 0.6, -row * 20), row * 20)
        target.rect.origin.y = ((start + distance) / row).rounded() * row
    }
}

private struct WheelColumn: View {
    nonisolated static let row = 40.0
    private static let loops = 200
    let title: LocalizedStringKey
    let unit: String
    let count: Int
    let start: Int
    let move: (Double) -> Void
    let phase: (Bool) -> Void
    @State private var position: ScrollPosition
    @State private var current: Int
    @State private var isReady = false

    init(title: LocalizedStringKey, unit: String, count: Int, start: Int, move: @escaping (Double) -> Void, phase: @escaping (Bool) -> Void) {
        self.title = title
        self.unit = unit
        self.count = count
        self.start = start
        self.move = move
        self.phase = phase
        let first = count * Self.loops / 2 + start
        _current = State(initialValue: first)
        _position = State(initialValue: ScrollPosition(y: Double(first) * Self.row))
    }

    var body: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
                ForEach(0..<count * Self.loops, id: \.self) { i in
                    Text(verbatim: String(format: "%02d", i % count))
                        .font(.system(size: 28, weight: .semibold, design: .rounded)).monospacedDigit()
                        .frame(maxWidth: .infinity).frame(height: Self.row)
                        .visualEffect { content, proxy in
                            // Wölbung wie bei einem echten Rad.
                            let middle = (proxy.bounds(of: .scrollView)?.midY ?? 0) - proxy.size.height / 2
                            let d = min(max(middle / (Self.row * 2.6), -1), 1)
                            return content
                                .rotation3DEffect(.degrees(d * 62), axis: (x: 1, y: 0, z: 0), perspective: 0.4)
                                .scaleEffect(1 - abs(d) * 0.22).opacity(1 - abs(d) * 0.78)
                        }
                        .onTapGesture { withAnimation(.smooth(duration: 0.3)) { position.scrollTo(y: Double(i) * Self.row) } }
                }
            }.scrollTargetLayout()
        }
        .contentMargins(.vertical, Self.row * 2, for: .scrollContent)
        .scrollTargetBehavior(WheelSnap(row: Self.row))
        .scrollPosition($position).scrollIndicators(.hidden)
        .onScrollGeometryChange(for: Double.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in
            guard isReady else { return }
            let raw = y / Self.row
            move(raw)
            let nearest = Int(raw.rounded())
            if nearest != current { current = nearest; Haptics.play(.selection) }
        }
        .onScrollPhaseChange { _, new in if isReady { phase(new != .idle) } }
        .onAppear {
            // Erst ab der gesetzten Anfangsstellung melden, sonst springt die Uhrzeit beim Öffnen.
            position.scrollTo(y: Double(current) * Self.row)
            Task { @MainActor in try? await Task.sleep(for: .milliseconds(250)); isReady = true }
        }
        .accessibilityHidden(true)
        .overlay {
            Color.clear.allowsHitTesting(false)
                .accessibilityElement().accessibilityLabel(title)
                .accessibilityValue(Text(verbatim: "\(current % count) \(unit)"))
                .accessibilityAdjustableAction { direction in step(direction == .increment ? 1 : -1) }
                .accessibilityIdentifier(count == 24 ? "wheel-hour" : "wheel-minute")
        }
    }

    private func step(_ by: Int) {
        current += by
        position.scrollTo(y: Double(current) * Self.row)
        move(Double(current))
        phase(false)
    }
}
