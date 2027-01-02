import SwiftUI
import TageshainCore

/// Zeichnet, was sich in einer Szene bewegt. Hängt nur von `t` (Sekunden) ab und braucht keine Bilddateien.
struct MotifCanvas: View {
    let motif: SceneMotif
    let hour: Double
    let accent: Color
    let t: Double
    /// Ort von Sonne oder Mond in einer Fläche der angegebenen Größe.
    let orb: (CGSize) -> CGPoint

    var body: some View {
        Canvas { context, size in
            var painter = Painter(context: context, size: size, t: t, hour: hour, accent: accent, orb: orb(size))
            painter.sky()
            painter.draw(motif)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct Painter {
    var context: GraphicsContext
    let size: CGSize
    let t: Double
    let hour: Double
    let accent: Color
    let orb: CGPoint

    private var w: Double { size.width }
    private var h: Double { size.height }
    /// Größe der Figuren: im ganzen Bild 1, im flachen Kopfbereich kleiner.
    private var k: Double { min(max(min(w, h) / 390, 0.55), 1.3) }
    private var isNight: Bool { Sky.stars(hour) > 0.3 }

    /// Fester „Zufall“ zwischen 0 und 1, damit jedes Bild gleich verteilt bleibt.
    private func rnd(_ i: Int, _ salt: Double) -> Double {
        let v = sin(Double(i + 1) * 12.9898 + salt * 78.233) * 43758.5453
        return v - v.rounded(.down)
    }
    /// Lückenlos verteilte Plätze: waagerecht und senkrecht, ohne Klumpen.
    private func column(_ i: Int) -> Double { (Double(i) * 0.7548776 + 0.13).truncatingRemainder(dividingBy: 1) }
    private func row(_ i: Int) -> Double { (Double(i) * 0.5698403 + 0.37).truncatingRemainder(dividingBy: 1) }
    /// Läuft von `-margin` bis `1 + margin` und beginnt dann von vorn.
    private func loop(_ x: Double, margin: Double = 0.15) -> Double {
        let span = 1 + 2 * margin
        var r = (x + margin).truncatingRemainder(dividingBy: span)
        if r < 0 { r += span }
        return r - margin
    }
    private func glow(_ p: CGPoint, _ radius: Double, _ color: Color, _ opacity: Double) {
        guard opacity > 0.01 else { return }
        context.fill(Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)),
                     with: .radialGradient(Gradient(colors: [color.opacity(opacity), color.opacity(0)]), center: p, startRadius: 0, endRadius: radius))
    }
    private func at(_ p: CGPoint, angle: Double = 0, scale: Double = 1) -> GraphicsContext {
        var c = context
        c.translateBy(x: p.x, y: p.y)
        c.rotate(by: .radians(angle))
        c.scaleBy(x: scale, y: scale)
        return c
    }

    // MARK: Himmel

    /// Funkelnde Sterne in der Nacht, ziehende Wolken am Tag.
    mutating func sky() {
        let stars = Sky.stars(hour)
        // Erstes Licht am Horizont.
        let dawn = Ease.inOut((hour - 3.6) / 1.4) * Ease.inOut((6.8 - hour) / 1)
        if dawn > 0 {
            var c = at(CGPoint(x: w * 0.3, y: h * 0.64))
            c.scaleBy(x: 1, y: 0.42)
            let r = w * 1.05
            c.fill(Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)), with: .radialGradient(Gradient(colors: [Color(hex: "#FFB27A").opacity(0.75 * dawn), Color(hex: "#E58AA0").opacity(0.4 * dawn), Color(hex: "#E58AA0").opacity(0)]), center: .zero, startRadius: 0, endRadius: r))
        }
        if stars > 0 {
            for i in 0..<26 {
                let p = CGPoint(x: column(i) * w, y: row(i) * h * 0.56)
                let twinkle = pow(max(0, sin(t * (1.4 + rnd(i, 3) * 1.8) + rnd(i, 4) * 6.28)), 3) * stars
                guard twinkle > 0.03 else { continue }
                let r = (2.5 + rnd(i, 5) * 3.5) * k * twinkle
                var star = Path()
                for (dx, dy) in [(1.0, 0.0), (0, 1)] {
                    star.move(to: CGPoint(x: p.x - dx * r, y: p.y - dy * r)); star.addLine(to: CGPoint(x: p.x + dx * r, y: p.y + dy * r))
                }
                context.stroke(star, with: .color(.white.opacity(twinkle)), style: .init(lineWidth: 1.1 * k, lineCap: .round))
                glow(p, r * 1.6, .white, 0.5 * twinkle)
            }
        } else {
            let tint: Color = hour > 16.6 ? Color(hex: "#FFD3BE") : hour < 8.5 ? Color(hex: "#FFF3E2") : .white
            for i in 0..<5 {
                let depth = 0.6 + rnd(i, 11) * 0.7
                let x = loop(rnd(i, 12) + Double(i) * 0.21 + t * 0.022 * depth, margin: 0.3) * w, y = (0.06 + 0.1 * Double(i) + rnd(i, 13) * 0.05) * h
                let c = at(CGPoint(x: x, y: y), scale: depth * k * 1.2)
                let puff = Gradient(colors: [tint.opacity(0.75), tint.opacity(0)])
                for (dx, dy, r) in [(-38.0, 6.0, 30.0), (-8, -7, 42), (30, 3, 34), (58, 10, 22)] {
                    var flat = c
                    flat.scaleBy(x: 1, y: 0.62)
                    flat.fill(Path(ellipseIn: CGRect(x: dx - r, y: dy - r, width: 2 * r, height: 2 * r)), with: .radialGradient(puff, center: CGPoint(x: dx, y: dy), startRadius: r * 0.15, endRadius: r))
                }
            }
        }
    }

    mutating func draw(_ motif: SceneMotif) {
        switch motif {
        case .mist: mist()
        case .birds: birds()
        case .fireflies: fireflies()
        case .balloons: balloons()
        case .butterflies: butterflies()
        case .seeds: seeds()
        case .seasonal: seasonal(Season(month: Day(.now).month))
        case .sunbeams: sunbeams()
        case .kites: kites()
        case .paperPlane: paperPlane()
        case .lanterns: lanterns()
        case .shootingStars: shootingStars()
        case .aurora: aurora()
        case .constellation: constellation()
        }
    }

    // MARK: Motive

    private func mist() {
        for i in 0..<9 {
            let depth = Double(i) / 8
            let x = loop(rnd(i, 21) + t * (0.035 + 0.03 * rnd(i, 22)) * (i.isMultiple(of: 2) ? 1 : -1), margin: 0.4) * w
            let y = h * (0.6 + 0.34 * depth) + sin(t * 0.6 + Double(i)) * 4
            var c = at(CGPoint(x: x, y: y))
            c.scaleBy(x: 1, y: 0.2)
            let r = w * (0.5 + 0.25 * rnd(i, 23))
            c.fill(Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)), with: .radialGradient(Gradient(colors: [.white.opacity(0.5), .white.opacity(0)]), center: .zero, startRadius: 0, endRadius: r))
        }
    }

    private func birds() {
        let color = isNight || Sky.isDark(hour) ? Color(hex: "#1B1730") : Color(hex: "#3B3A4A")
        func bird(_ p: CGPoint, _ s: Double, _ flap: Double) {
            let lift = sin(flap) * 7
            var wing = Path()
            wing.move(to: CGPoint(x: -12, y: -lift))
            wing.addQuadCurve(to: .zero, control: CGPoint(x: -6, y: -lift * 0.4 - 6))
            wing.addQuadCurve(to: CGPoint(x: 12, y: -lift), control: CGPoint(x: 6, y: -lift * 0.4 - 6))
            at(p, angle: -0.08, scale: s).stroke(wing, with: .color(color.opacity(0.85)), style: .init(lineWidth: 2.1, lineCap: .round, lineJoin: .round))
        }
        // Ein Keil und einige Nachzügler.
        for (flock, count, speed, top, scale) in [(0, 9, 0.2, 0.24, 1.0), (1, 5, 0.13, 0.12, 0.62)] {
            let lead = loop(0.1 - Double(flock) * 0.18 + t * speed, margin: 0.45)
            for i in 0..<count {
                let row = Double((i + 1) / 2), side = i.isMultiple(of: 2) ? 1.0 : -1.0
                let x = lead * w - row * 25 * k * scale, y = h * (top + (h < w ? 0.24 : 0) - 0.02 * sin(t * 0.7)) + side * row * 13 * k * scale + sin(t * 1.3 + Double(i)) * 2.5
                bird(CGPoint(x: x, y: y), k * scale * (0.9 + 0.2 * rnd(i, 31)), t * 9 + Double(i) * 0.7 + Double(flock))
            }
        }
    }

    private func fireflies() {
        for i in 0..<34 {
            let a = t * (0.5 + rnd(i, 41) * 0.7) + rnd(i, 42) * 6.28
            let p = CGPoint(x: column(i) * w + sin(a) * 26 * k + cos(a * 0.6) * 12, y: h * (0.46 + row(i) * 0.5) + cos(a * 1.3) * 18 * k)
            let light = pow(0.5 + 0.5 * sin(t * (1.6 + rnd(i, 45) * 1.6) + rnd(i, 46) * 6.28), 2) * Ease.out(t * 1.2 - rnd(i, 47) * 0.8)
            glow(p, (9 + rnd(i, 48) * 9) * k, Color(hex: "#FFE27A"), 0.75 * light)
            glow(p, 2.6 * k, Color(hex: "#FFFBE0"), light)
        }
    }

    private func balloons() {
        let looks = [("#E4572E", "#FFD166"), ("#2A7F9E", "#F4F1DE"), ("#7B4B94", "#F7A072"), ("#3E7D5A", "#F2E3BC")]
        for (i, place) in [(0.2, 0.34, 1.15), (0.83, 0.2, 0.8), (0.64, 0.62, 0.55), (0.36, 0.13, 0.42)].enumerated() {
            let (x, y, s) = place
            let rise = (1 - Ease.out(t / (2.3 + Double(i) * 0.3))) * 0.5
            let p = CGPoint(x: x * w + sin(t * 0.5 + Double(i) * 2) * 9 * k + t * 2.5 * s, y: (y + rise) * h - t * 2.2)
            let c = at(p, angle: sin(t * 0.8 + Double(i)) * 0.035, scale: s * k)
            let (a, b) = (Color(hex: looks[i].0), Color(hex: looks[i].1))
            var hull = Path()
            hull.move(to: CGPoint(x: -9, y: 52))
            hull.addCurve(to: CGPoint(x: 0, y: -46), control1: CGPoint(x: -34, y: 24), control2: CGPoint(x: -56, y: -44))
            hull.addCurve(to: CGPoint(x: 9, y: 52), control1: CGPoint(x: 56, y: -44), control2: CGPoint(x: 34, y: 24))
            hull.closeSubpath()
            var inside = c
            inside.clip(to: hull)
            inside.fill(Path(CGRect(x: -60, y: -60, width: 120, height: 120)), with: .color(a))
            for (width, color) in [(56.0, b), (30.0, a), (10.0, b)] {
                inside.fill(Path(ellipseIn: CGRect(x: -width / 2, y: -52, width: width, height: 112)), with: .color(color))
            }
            inside.fill(Path(CGRect(x: -60, y: -60, width: 120, height: 120)), with: .linearGradient(Gradient(colors: [.white.opacity(0.28), .clear, .black.opacity(0.24)]), startPoint: CGPoint(x: -40, y: -30), endPoint: CGPoint(x: 42, y: 30)))
            var ropes = Path()
            for x in [-7.0, 7] { ropes.move(to: CGPoint(x: x, y: 52)); ropes.addLine(to: CGPoint(x: x * 0.8, y: 66)) }
            c.stroke(ropes, with: .color(Color(hex: "#5B4636")), lineWidth: 1)
            c.fill(Path(roundedRect: CGRect(x: -7, y: 66, width: 14, height: 11), cornerRadius: 3), with: .color(Color(hex: "#8A5A36")))
        }
    }

    private func butterflies() {
        let colors = ["#F28F3B", "#5B8DEF", "#E86A92", "#F2C14E", "#8E6BBF", "#F28F3B", "#FFFFFF"].map { Color(hex: $0) }
        for i in 0..<7 {
            let pace = 0.55 + rnd(i, 61) * 0.35, a = t * pace + rnd(i, 62) * 6.28
            let x = loop(column(i) + t * 0.07 * (i.isMultiple(of: 2) ? 1 : -1)) * w + sin(a * 2.3) * 22 * k
            let p = CGPoint(x: x, y: h * (0.18 + 0.62 * row(i)) + sin(a * 3) * 20 * k + cos(a * 1.4) * 14 * k)
            let c = at(p, angle: (i.isMultiple(of: 2) ? 0.45 : -0.45) + sin(a * 2) * 0.25, scale: k * (0.75 + rnd(i, 65) * 0.6))
            let open = 0.25 + 0.75 * abs(sin(t * (7 + rnd(i, 66) * 3) + Double(i)))
            for side in [-1.0, 1] {
                var wing = c
                wing.scaleBy(x: side * open, y: 1)
                var upper = Path()
                upper.move(to: .zero)
                upper.addCurve(to: CGPoint(x: 1, y: 2), control1: CGPoint(x: 6, y: -24), control2: CGPoint(x: 30, y: -12))
                var lower = Path()
                lower.move(to: CGPoint(x: 0, y: 1))
                lower.addCurve(to: CGPoint(x: 0, y: 5), control1: CGPoint(x: 24, y: 2), control2: CGPoint(x: 10, y: 24))
                wing.fill(upper, with: .color(colors[i])); wing.fill(lower, with: .color(colors[i].mix(with: .black, by: 0.14)))
                wing.stroke(upper, with: .color(.black.opacity(0.35)), lineWidth: 0.8)
            }
            c.fill(Path(roundedRect: CGRect(x: -1.1, y: -6, width: 2.2, height: 14), cornerRadius: 1.1), with: .color(Color(hex: "#3A2E2A")))
        }
    }

    private func seeds() {
        for i in 0..<24 {
            let pace = 0.06 + rnd(i, 71) * 0.07
            let p = CGPoint(x: loop(column(i) * 1.3 - 0.15 + t * pace) * w, y: loop(row(i) * 1.3 - 0.15 - t * pace * 0.7) * h + sin(t * 1.1 + Double(i)) * 9)
            let c = at(p, angle: 0.35 + sin(t * 0.9 + Double(i)) * 0.3, scale: k * (0.6 + rnd(i, 74) * 0.8))
            var lines = Path()
            lines.move(to: CGPoint(x: 0, y: 14)); lines.addLine(to: .zero)
            for ray in -4...4 {
                let a = Double(ray) * 0.32
                lines.move(to: .zero); lines.addLine(to: CGPoint(x: sin(a) * 13, y: -cos(a) * 11))
            }
            // Dunkler Hauch darunter, damit die Schirmchen auch vor hellem Himmel sichtbar sind.
            c.stroke(lines, with: .color(accent.opacity(0.35)), style: .init(lineWidth: 2.2, lineCap: .round))
            c.stroke(lines, with: .color(.white), style: .init(lineWidth: 1, lineCap: .round))
            c.fill(Path(ellipseIn: CGRect(x: -1.4, y: 12, width: 2.8, height: 6)), with: .color(Color(hex: "#7A5C3E")))
        }
    }

    private func seasonal(_ season: Season) {
        let count = season == .winter ? 110 : 36
        for i in 0..<count {
            let near = 0.5 + rnd(i, 81) * 0.8, speed = (season == .winter ? 0.09 : 0.11) * near
            let sway = sin(t * (0.9 + rnd(i, 82)) + rnd(i, 83) * 6.28)
            let up = season == .summer
            let p = CGPoint(x: loop(column(i) * 1.3 - 0.15 + t * 0.02 * near) * w + sway * 14 * k, y: loop(row(i) * 1.3 - 0.15 + t * speed * (up ? -0.5 : 1)) * h)
            switch season {
            case .winter:
                let r = (1.6 + rnd(i, 86) * 3.4) * k * near
                glow(p, r * 2, Color(hex: "#7FA6C9"), 0.22)
                context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.95)))
            case .spring:
                var c = at(p, angle: t * 1.2 + Double(i), scale: k * near)
                c.scaleBy(x: 0.45 + 0.55 * abs(cos(t * 1.7 + Double(i))), y: 1)
                c.fill(LeafShape().path(in: CGRect(x: -6, y: -6, width: 12, height: 12)), with: .color(Color(hex: i.isMultiple(of: 3) ? "#FFFFFF" : i.isMultiple(of: 2) ? "#F7A8C4" : "#F48FB1")))
            case .autumn:
                var c = at(p, angle: t * 1.3 + Double(i) + sway * 0.6, scale: k * near)
                c.scaleBy(x: 0.4 + 0.6 * abs(cos(t * 1.4 + Double(i))), y: 1)
                c.fill(LeafShape().path(in: CGRect(x: -9, y: -9, width: 18, height: 18)), with: .color(Color(hex: ["#D9692B", "#E3A72F", "#B5442E", "#9A7B2F"][i % 4])))
            case .summer:
                glow(p, 7 * k * near, Color(hex: "#FFD34D"), 0.55 + 0.35 * sway)
                context.fill(Path(ellipseIn: CGRect(x: p.x - 1.4, y: p.y - 1.4, width: 2.8, height: 2.8)), with: .color(Color(hex: "#FFF6CF")))
            }
        }
    }

    private func sunbeams() {
        let far = hypot(w, h) * 0.85 * Ease.out(t / 1.6)
        guard far > 1 else { return }
        var soft = context
        soft.addFilter(.blur(radius: 7 * k))
        soft.drawLayer { layer in for i in 0..<14 {
            let a = Double(i) / 14 * .pi * 2 + t * 0.12, half = 0.075 + 0.045 * sin(t * 0.9 + Double(i) * 1.9)
            var ray = Path()
            ray.move(to: orb)
            ray.addLine(to: CGPoint(x: orb.x + cos(a - half) * far, y: orb.y + sin(a - half) * far))
            ray.addLine(to: CGPoint(x: orb.x + cos(a + half) * far, y: orb.y + sin(a + half) * far))
            ray.closeSubpath()
            layer.fill(ray, with: .radialGradient(Gradient(colors: [Color(hex: "#FFE08A").opacity(0.5), Color(hex: "#FFF3C9").opacity(0)]), center: orb, startRadius: 20 * k, endRadius: far))
        } }
        glow(orb, 120 * k, Color(hex: "#FFE9A8"), 0.5 + 0.12 * sin(t * 1.6))
        // Lichtflecken auf der Linie durch die Bildmitte.
        for (step, r, alpha) in [(0.45, 16.0, 0.28), (0.8, 9, 0.35), (1.25, 26, 0.2), (1.6, 12, 0.28)] {
            glow(CGPoint(x: orb.x + (w / 2 - orb.x) * step * 2 + sin(t * 0.5) * 6, y: orb.y + (h / 2 - orb.y) * step), r * k, .white, alpha * Ease.out(t - 0.6))
        }
    }

    private func kites() {
        let looks = [("#E4572E", "#FFD166"), ("#2A7F9E", "#9BD3E0"), ("#8E4B9E", "#F7A8C4")]
        for (i, place) in [(0.24, 0.24, 1.2), (0.78, 0.14, 0.9), (0.86, 0.5, 0.7)].enumerated() {
            let (x, y, s) = place, a = t * 1.1 + Double(i) * 2.1
            let enter = 1 - Ease.out(t / (1.5 + Double(i) * 0.3))
            let p = CGPoint(x: x * w + sin(a) * 20 * k, y: (y + enter * 0.5) * h + cos(a * 1.4) * 12 * k), tilt = 0.35 * sin(a + 0.5) + (x < 0.5 ? -0.3 : 0.3)
            let hand = CGPoint(x: w * (x < 0.5 ? 0.42 : 0.6), y: h * 0.84)
            var cord = Path()
            cord.move(to: p)
            cord.addQuadCurve(to: hand, control: CGPoint(x: (p.x + hand.x) / 2, y: (p.y + hand.y) / 2 + 50 * k))
            context.stroke(cord, with: .color(.white.opacity(0.7)), lineWidth: 0.9)
            let c = at(p, angle: tilt, scale: s * k)
            var tail = Path()
            tail.move(to: CGPoint(x: 0, y: 30))
            for step in 1...18 { let u = Double(step); tail.addLine(to: CGPoint(x: sin(u * 0.55 - t * 6) * u * 0.55, y: 30 + u * 3.4)) }
            let (one, two) = (Color(hex: looks[i].0), Color(hex: looks[i].1))
            c.stroke(tail, with: .color(one), style: .init(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            let top = CGPoint(x: 0, y: -24), right = CGPoint(x: 18, y: -4), bottom = CGPoint(x: 0, y: 30), left = CGPoint(x: -18, y: -4), mid = CGPoint(x: 0, y: -4)
            for (corners, color) in [([top, right, mid], one), ([right, bottom, mid], two), ([bottom, left, mid], one.mix(with: .black, by: 0.12)), ([left, top, mid], two.mix(with: .white, by: 0.25))] {
                var part = Path()
                part.addLines(corners); part.closeSubpath()
                c.fill(part, with: .color(color))
            }
        }
    }

    private func paperPlane() {
        func spot(_ u: Double) -> CGPoint {
            // Ein Bogen mit Looping in der Mitte.
            let turn = Ease.inOut((u - 0.38) / 0.3) * .pi * 2, r = 0.13 * min(w, h)
            return CGPoint(x: w * (-0.15 + 1.3 * u) + sin(turn) * r, y: h * (0.66 - 0.42 * u + 0.05 * sin(u * 7)) - (1 - cos(turn)) * r)
        }
        let u = (t / 3.6).truncatingRemainder(dividingBy: 1.35)
        var trail = Path()
        let from = max(0, u - 0.5)
        trail.move(to: spot(from))
        for step in 1...60 { trail.addLine(to: spot(from + (u - from) * Double(step) / 60)) }
        context.stroke(trail, with: .color(.white.opacity(0.9)), style: .init(lineWidth: 2 * k, lineCap: .round, dash: [5 * k, 7 * k], dashPhase: -from * 900))
        let p = spot(u), next = spot(u + 0.004)
        let c = at(p, angle: atan2(next.y - p.y, next.x - p.x), scale: 1.25 * k)
        func sheet(_ points: [(Double, Double)], _ color: Color) {
            var part = Path()
            part.addLines(points.map { CGPoint(x: $0.0, y: $0.1) }); part.closeSubpath()
            c.fill(part, with: .color(color))
        }
        sheet([(26, 0), (-20, -17), (-10, -2)], .white)
        sheet([(26, 0), (-10, -2), (-12, 10)], Color(hex: "#B9C9D6"))
        sheet([(26, 0), (-6, 1), (-18, 15)], Color(hex: "#E9F0F5"))
    }

    private func lanterns() {
        for i in 0..<16 {
            let near = 0.35 + rnd(i, 101) * 0.85
            let p = CGPoint(x: column(i) * w + sin(t * 0.6 + Double(i)) * 12 * k, y: loop(row(i) * 1.3 - 0.05 - t * 0.05 * (0.5 + near)) * h)
            let flicker = 0.85 + 0.15 * sin(t * 7 + Double(i) * 2.3)
            glow(p, 46 * k * near, Color(hex: "#FFB347"), 0.5 * flicker)
            let c = at(p, angle: sin(t * 0.9 + Double(i)) * 0.07, scale: k * near)
            var shell = Path()
            shell.move(to: CGPoint(x: -10, y: 15))
            shell.addCurve(to: CGPoint(x: 0, y: -18), control1: CGPoint(x: -18, y: -4), control2: CGPoint(x: -14, y: -18))
            shell.addCurve(to: CGPoint(x: 10, y: 15), control1: CGPoint(x: 14, y: -18), control2: CGPoint(x: 18, y: -4))
            shell.closeSubpath()
            c.fill(shell, with: .linearGradient(Gradient(colors: [Color(hex: "#E8743B"), Color(hex: "#FFB84D"), Color(hex: "#FFF1B8")]), startPoint: CGPoint(x: 0, y: -18), endPoint: CGPoint(x: 0, y: 15)))
            c.fill(Path(ellipseIn: CGRect(x: -5, y: 11, width: 10, height: 6)), with: .color(Color(hex: "#FFFBE6").opacity(flicker)))
        }
    }

    private func shootingStars() {
        for i in 0..<13 {
            let cycle = 4.6, local = (t - 0.3 - Double(i) * 0.32).truncatingRemainder(dividingBy: cycle)
            guard t > 0.3 + Double(i) * 0.32, local < 0.95 else { continue }
            let u = local / 0.95, reach = w * 0.75
            let start = CGPoint(x: w * (0.4 + column(i) * 0.6), y: h * (0.02 + row(i) * 0.3))
            let head = CGPoint(x: start.x - reach * Ease.out(u), y: start.y + reach * 0.5 * Ease.out(u))
            let tail = CGPoint(x: head.x + reach * 0.42 * (1 - u * 0.5), y: head.y - reach * 0.21 * (1 - u * 0.5)), alpha = sin(u * .pi)
            var streak = Path()
            streak.move(to: tail); streak.addLine(to: head)
            context.stroke(streak, with: .linearGradient(Gradient(colors: [.white.opacity(0), .white.opacity(alpha)]), startPoint: tail, endPoint: head), style: .init(lineWidth: 2.8 * k, lineCap: .round))
            glow(head, 14 * k, Color(hex: "#DDE9FF"), alpha)
        }
    }

    private func aurora() {
        var c = context
        c.blendMode = .plusLighter
        let shown = Ease.out(t / 1.4), bands = 96, step = w / Double(bands)
        for (layer, hexes) in [("#4BE3A4", "#3A8DDE"), ("#7CF0C8", "#8A5BE0"), ("#3CCB9B", "#C158C8")].enumerated() {
            let l = Double(layer)
            for i in 0...bands {
                let u = Double(i) / Double(bands)
                let foot = h * (0.34 + 0.09 * l + 0.05 * sin(u * 5 + t * 0.55 + l * 1.7) + 0.025 * sin(u * 12 - t * 0.8 + l))
                let tall = h * (0.2 + 0.07 * sin(u * 8 + t * 0.9 + l * 2)) * shown
                let light = (0.2 + 0.14 * sin(u * 15 + t * 1.7 + l * 3)) * shown
                // Kanten auf ganzen Bildpunkten, sonst entstehen feine Streifen.
                let left = ((u * w - step / 2) * 3).rounded() / 3, right = ((u * w + step / 2) * 3).rounded() / 3
                let box = CGRect(x: left, y: foot - tall, width: right - left, height: tall * 1.12)
                c.fill(Path(box), with: .linearGradient(Gradient(stops: [.init(color: Color(hex: hexes.1).opacity(0), location: 0), .init(color: Color(hex: hexes.1).opacity(light * 0.7), location: 0.4),
                                                                         .init(color: Color(hex: hexes.0).opacity(light), location: 0.86), .init(color: Color(hex: hexes.0).opacity(0), location: 1)]),
                                                         startPoint: CGPoint(x: 0, y: box.minY), endPoint: CGPoint(x: 0, y: box.maxY)))
            }
        }
    }

    /// Ein Sternbild in Form eines Blattes zeichnet sich Linie für Linie.
    private func constellation() {
        let side = min(w * 0.4, h * 0.62), origin = CGPoint(x: w * 0.94 - side, y: h * 0.075)
        func place(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: origin.x + x * side, y: origin.y + y * side * 0.8) }
        let points = [place(0.02, 1), place(0.08, 0.62), place(0.3, 0.26), place(0.64, 0.08), place(1, 0), place(0.92, 0.38), place(0.72, 0.72), place(0.38, 0.94), place(0.02, 1), place(0.44, 0.56), place(0.72, 0.3), place(1, 0)]
        let progress = max(0, t - 0.35) / 1.9 * Double(points.count - 1)
        for i in 1..<points.count where progress > Double(i - 1) {
            let part = Ease.inOut(progress - Double(i - 1)), a = points[i - 1], b = points[i]
            var line = Path()
            line.move(to: a); line.addLine(to: CGPoint(x: a.x + (b.x - a.x) * part, y: a.y + (b.y - a.y) * part))
            context.stroke(line, with: .color(Color(hex: "#BFD4FF").opacity(0.65)), style: .init(lineWidth: 1.3 * k, lineCap: .round))
        }
        for (i, p) in points.enumerated() {
            let lit = Ease.out(progress - Double(i) + 1) * (0.8 + 0.2 * sin(t * 3 + Double(i)))
            glow(p, 13 * k, Color(hex: "#CFE0FF"), 0.8 * lit)
            glow(p, 4.5 * k, .white, lit)
        }
    }
}
