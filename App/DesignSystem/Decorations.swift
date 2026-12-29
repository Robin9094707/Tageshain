import SwiftUI

/// Tageshain-Zeichen: zwei Blätter in einem Zeitkreis.
struct LeafShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.minY), control1: CGPoint(x: r.minX - r.width * 0.05, y: r.midY * 0.9), control2: CGPoint(x: r.midX, y: r.minY))
        p.addCurve(to: CGPoint(x: r.minX, y: r.maxY), control1: CGPoint(x: r.maxX, y: r.midY), control2: CGPoint(x: r.midX * 1.1, y: r.maxY * 1.02))
        return p
    }
}

struct TageshainLogo: View {
    var color: Color = .accentColor
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().trim(from: 0.04, to: 0.88).stroke(color.opacity(0.35), style: .init(lineWidth: s * 0.05, lineCap: .round)).rotationEffect(.degrees(-90))
                Circle().trim(from: 0.04, to: 0.36).stroke(color, style: .init(lineWidth: s * 0.05, lineCap: .round)).rotationEffect(.degrees(-90))
                LeafShape().fill(color.gradient).frame(width: s * 0.32, height: s * 0.36).offset(x: s * 0.16, y: -s * 0.1)
                LeafShape().fill(color.opacity(0.75).gradient).frame(width: s * 0.26, height: s * 0.28).scaleEffect(x: -1).offset(x: -s * 0.13, y: s * 0.02)
                Capsule().fill(color).frame(width: s * 0.035, height: s * 0.3).offset(y: s * 0.18)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("Tageshain")
    }
}

/// Dezente fallende Blätter. Läuft einmalig und endet von selbst.
struct FallingLeaves: View {
    let trigger: Int
    @Environment(\.theme) private var theme
    @State private var start: Date?

    var body: some View {
        ZStack {
            if let start, theme.animatesDecoration {
                TimelineView(.animation) { context in
                    let t = context.date.timeIntervalSince(start)
                    Canvas { canvas, size in
                        for i in 0..<18 {
                            let seed = Double(i)
                            let local = t - seed * 0.09
                            guard local > 0 else { continue }
                            let x = size.width * (seed * 0.618).truncatingRemainder(dividingBy: 1) + sin(local * 2 + seed) * 22
                            let y = local * (110 + (seed * 37).truncatingRemainder(dividingBy: 70)) - 30
                            var leaf = canvas
                            leaf.opacity = max(0, 1 - local / 4)
                            leaf.translateBy(x: x, y: y)
                            leaf.rotate(by: .radians(local * 1.4 + seed))
                            leaf.fill(LeafShape().path(in: CGRect(x: -8, y: -8, width: 16, height: 16)), with: .color(i % 3 == 0 ? .orange.opacity(0.8) : theme.accent))
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
        .task(id: trigger) {
            guard trigger > 0 else { return }
            start = .now
            try? await Task.sleep(for: .seconds(5))
            start = nil
        }
    }
}

/// Easter Egg: ein Baum, der mit jedem Antippen wächst.
struct GrowingTree: View {
    let stage: Int
    @Environment(\.theme) private var theme

    var body: some View {
        Canvas { context, size in
            func branch(_ from: CGPoint, _ angle: Double, _ length: Double, _ depth: Int) {
                let to = CGPoint(x: from.x + cos(angle) * length, y: from.y + sin(angle) * length)
                var p = Path()
                p.move(to: from)
                p.addLine(to: to)
                context.stroke(p, with: .color(Color(hex: "#8A6A4F")), style: .init(lineWidth: max(1.5, Double(depth) * 1.6), lineCap: .round))
                if depth <= 1 {
                    context.fill(Path(ellipseIn: CGRect(x: to.x - 5, y: to.y - 5, width: 10, height: 10)), with: .color(theme.accent.opacity(0.85)))
                    return
                }
                branch(to, angle - 0.42, length * 0.76, depth - 1)
                branch(to, angle + 0.38, length * 0.72, depth - 1)
            }
            let depth = min(max(stage, 1), 7)
            branch(CGPoint(x: size.width / 2, y: size.height), -.pi / 2, size.height * 0.12 + Double(depth) * size.height * 0.018, depth)
        }
        .frame(height: 170)
        .accessibilityLabel("Ein kleiner Baum wächst")
    }
}
