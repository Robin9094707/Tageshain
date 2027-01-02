import SwiftUI
import TageshainCore

/// Fließender Himmel über 24 Stunden. Zwischen den festen Zeiten werden die Farben gemischt.
enum Sky {
    private struct Stop { let hour: Double, top: String, middle: String, bottom: String, shade: Double }
    private static let night = ("#0C1630", "#1D2C52", "#38507A"), dawn = ("#F9D9B8", "#FBEBD3", "#F4C9A6")
    private static let day = ("#A9D5EE", "#D3EAF3", "#F1F6EA"), dusk = ("#3F3D72", "#8A5C8C", "#E79A77")
    private static func stop(_ hour: Double, _ c: (String, String, String), _ shade: Double) -> Stop { Stop(hour: hour, top: c.0, middle: c.1, bottom: c.2, shade: shade) }
    private static let stops = [stop(0, night, 0.6), stop(5, night, 0.6), stop(6, dawn, 0.05), stop(8.5, dawn, 0.05), stop(10, day, 0), stop(16.3, day, 0),
                                stop(17.5, dusk, 0.35), stop(19.5, dusk, 0.35), stop(21, night, 0.6), stop(24, night, 0.6)]

    private static func pair(_ hour: Double) -> (Stop, Stop, Double) {
        let h = min(max(hour, 0), 24)
        let i = max((stops.firstIndex { $0.hour >= h } ?? 1), 1)
        let a = stops[i - 1], b = stops[i]
        return (a, b, (h - a.hour) / (b.hour - a.hour))
    }

    static func colors(_ hour: Double) -> [Color] {
        let (a, b, t) = pair(hour)
        return [Color(hex: a.top).mix(with: Color(hex: b.top), by: t), Color(hex: a.middle).mix(with: Color(hex: b.middle), by: t), Color(hex: a.bottom).mix(with: Color(hex: b.bottom), by: t)]
    }
    static func shade(_ hour: Double) -> Double { let (a, b, t) = pair(hour); return a.shade + (b.shade - a.shade) * t }
    static func isDark(_ hour: Double) -> Bool { hour < 5.5 || hour >= 16.8 }
    static func text(_ hour: Double) -> Color { isDark(hour) ? .white : Color(hex: "#1D2A23") }
    /// 0 = Tag, 1 = Sterne voll sichtbar.
    static func stars(_ hour: Double) -> Double { hour < 12 ? min(max((5.8 - hour) / 0.8, 0), 1) : min(max((hour - 19.8) / 1.2, 0), 1) }

    static func hour(of date: Date) -> Double { Double(TimeOfDay(date).minutes) / 60 }
}

/// Hügellandschaft mit Sonne oder Mond. Reine Zeichnung ohne Bilddateien.
struct Landscape: View, Animatable {
    /// Stunde, auch über 24 hinaus. So läuft der Himmel beim Drehen über Mitternacht einfach weiter.
    private var position: Double
    let accent: Color
    /// Anteil der Höhe, den die Hügel einnehmen.
    var hills = 0.42
    /// 0 = Gestirn unter dem Horizont, 1 = an seinem Platz.
    var rise = 1.0
    /// Feste Stelle für die Sonne; sonst steht sie rechts und wandert leicht.
    var orbAt: UnitPoint?
    /// Sonne und Mond ziehen im Bogen über den ganzen Himmel.
    var travels = false
    var showsTrees = true
    /// Waagerechter Weg des Gestirns, wenn es wandert (Anteile der Breite).
    var path = 0.64...0.92
    /// Größe von Sonne und Mond.
    var orbScale = 1.0

    init(hour: Double, accent: Color, hills: Double = 0.42, rise: Double = 1, orbAt: UnitPoint? = nil, travels: Bool = false, showsTrees: Bool = true, path: ClosedRange<Double> = 0.64...0.92, orbScale: Double = 1) {
        position = hour
        self.accent = accent
        self.hills = hills
        self.rise = rise
        self.orbAt = orbAt
        self.travels = travels
        self.showsTrees = showsTrees
        self.path = path
        self.orbScale = orbScale
    }

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(position, rise) }
        set { position = newValue.first; rise = newValue.second }
    }

    private var hour: Double {
        let r = position.truncatingRemainder(dividingBy: 24)
        return r < 0 ? r + 24 : r
    }

    var body: some View {
        let sky = Sky.colors(hour), shade = Sky.shade(hour), stars = Sky.stars(hour)
        GeometryReader { geo in
            let size = geo.size
            let horizon = size.height * (1 - hills)
            let place = orb(size)
            ZStack {
                LinearGradient(colors: sky, startPoint: .top, endPoint: .bottom)
                if stars > 0 { starField(horizon).opacity(stars) }
                disc(isMoon: stars > 0.5).scaleEffect(orbScale).position(x: place.x, y: place.y)
                hill(size, top: horizon, wave: 0.10, shift: 0.4, color: tone(0.42, sky[1], shade))
                if showsTrees { trees(size, top: horizon + size.height * hills * 0.26, leaf: tone(0.9, sky[1], shade).mix(with: .black, by: 0.1), trunk: Color(hex: "#6E523A").mix(with: .black, by: shade)) }
                hill(size, top: horizon + size.height * hills * 0.26, wave: 0.12, shift: 2.3, color: tone(0.72, sky[1], shade))
                hill(size, top: horizon + size.height * hills * 0.55, wave: 0.09, shift: 4.4, color: tone(1, sky[1], shade))
            }
        }
        .clipped().allowsHitTesting(false).accessibilityHidden(true)
    }

    /// Mittelpunkt von Sonne oder Mond in einer Fläche dieser Größe.
    func orb(_ size: CGSize) -> CGPoint {
        let horizon = size.height * (1 - hills)
        if travels {
            // Sonne von 5 bis 20:24 Uhr, danach der Mond bis zum Morgen.
            let isNight = Sky.stars(hour) > 0.5
            let progress = isNight ? ((hour < 12 ? hour + 24 : hour) - 20.4) / 9 : (hour - 5.4) / 15
            let p = min(max(progress, 0), 1)
            return CGPoint(x: size.width * (path.lowerBound + (path.upperBound - path.lowerBound) * p), y: horizon * (1.12 - 0.82 * sin(p * .pi)))
        }
        let x = Sky.stars(hour) > 0.5 ? 0.86 : 0.79 + min(max((hour - 5) / 15.5, 0), 1) * 0.1
        return CGPoint(x: (orbAt.map { Double($0.x) } ?? x) * size.width, y: horizon * ((orbAt.map { Double($0.y) } ?? 0.62) + (1 - rise) * 0.7) + 6)
    }

    private func disc(isMoon: Bool) -> some View {
        let warm = hour < 9.5 ? Color(hex: "#FFB35C") : hour < 16.5 ? Color(hex: "#FFD977") : Color(hex: "#FFC08A")
        let color = isMoon ? Color(hex: "#F4F1DE") : warm
        return ZStack {
            Circle().fill(RadialGradient(colors: [color.opacity(0.5), color.opacity(0)], center: .center, startRadius: 12, endRadius: 64)).frame(width: 128, height: 128)
            if isMoon { Image(systemName: "moon.fill").font(.system(size: 34)).foregroundStyle(color) } else { Circle().fill(color).frame(width: 42, height: 42) }
        }
    }

    private func starField(_ horizon: Double) -> some View {
        Canvas { context, size in
            for i in 0..<38 {
                let x = (Double(i) * 0.7549).truncatingRemainder(dividingBy: 1) * size.width
                let y = (Double(i) * 0.5698).truncatingRemainder(dividingBy: 1) * horizon
                let r = i.isMultiple(of: 5) ? 1.5 : 0.9
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(.white.opacity(i.isMultiple(of: 3) ? 0.9 : 0.5)))
            }
        }
    }

    private func tone(_ tone: Double, _ sky: Color, _ shade: Double) -> Color { accent.mix(with: sky, by: (1 - tone) * 0.8).mix(with: .black, by: shade * tone) }

    /// Höhe der Hügelkante an der Stelle `x` (0 bis 1).
    private func crest(_ x: Double, _ size: CGSize, top: Double, wave: Double, shift: Double) -> Double {
        let height = size.height * hills * wave * 2
        return top + sin(x * 4.6 + shift) * height + sin(x * 9 + shift) * height * 0.25
    }

    private func hill(_ size: CGSize, top: Double, wave: Double, shift: Double, color: Color) -> some View {
        Path { p in
            p.move(to: CGPoint(x: 0, y: size.height))
            for step in 0...40 {
                let x = Double(step) / 40
                p.addLine(to: CGPoint(x: x * size.width, y: crest(x, size, top: top, wave: wave, shift: shift)))
            }
            p.addLine(to: CGPoint(x: size.width, y: size.height))
            p.closeSubpath()
        }.fill(LinearGradient(colors: [color, color.mix(with: .black, by: 0.12)], startPoint: .top, endPoint: .bottom))
    }

    private func trees(_ size: CGSize, top: Double, leaf: Color, trunk: Color) -> some View {
        Canvas { context, _ in
            for (x, scale) in [(0.27, 0.75), (0.35, 1.15), (0.44, 0.85), (0.62, 1.0), (0.69, 0.7)] {
                let h = size.height * hills * 0.26 * scale
                TreeDrawing.draw(in: &context, at: CGPoint(x: size.width * x, y: crest(x, size, top: top, wave: 0.12, shift: 2.3) + h * 0.12), height: h, leaf: leaf, trunk: trunk)
            }
        }
    }
}

/// Einfacher runder Baum, gemeinsam genutzt von Landschaft und Hain.
enum TreeDrawing {
    static func draw(in context: inout GraphicsContext, at foot: CGPoint, height h: Double, leaf: Color, trunk: Color) {
        var stem = Path()
        stem.move(to: foot)
        stem.addLine(to: CGPoint(x: foot.x, y: foot.y - h * 0.55))
        context.stroke(stem, with: .color(trunk), style: .init(lineWidth: max(1.5, h * 0.07), lineCap: .round))
        for (dx, dy, d) in [(-0.17, 0.52, 0.42), (0.17, 0.54, 0.4), (0.0, 0.74, 0.5)] {
            context.fill(Path(ellipseIn: CGRect(x: foot.x + h * (dx - d / 2), y: foot.y - h * (dy + d / 2), width: h * d, height: h * d)), with: .color(leaf))
        }
        context.fill(Path(ellipseIn: CGRect(x: foot.x - h * 0.13, y: foot.y - h * 0.92, width: h * 0.2, height: h * 0.16)), with: .color(.white.opacity(0.14)))
    }
}

/// Sieben Plätze von Montag bis Sonntag; je mehr erledigt ist, desto größer der Baum.
struct GroveCanvas: View {
    let counts: [Int]
    let accent: Color

    var body: some View {
        Canvas { context, size in
            let ground = size.height * 0.86
            var hill = Path()
            hill.move(to: CGPoint(x: 0, y: size.height))
            hill.addLine(to: CGPoint(x: 0, y: ground))
            hill.addQuadCurve(to: CGPoint(x: size.width, y: ground), control: CGPoint(x: size.width / 2, y: ground - size.height * 0.12))
            hill.addLine(to: CGPoint(x: size.width, y: size.height))
            context.fill(hill, with: .color(accent.opacity(0.28)))
            for (i, count) in counts.prefix(7).enumerated() {
                let slot = size.width / 7
                let x = slot * (Double(i) + 0.5), u = x / size.width
                let foot = CGPoint(x: x, y: ground - size.height * 0.12 * 2 * u * (1 - u) + 3)
                if count > 0 {
                    TreeDrawing.draw(in: &context, at: foot, height: min(size.height * 0.8, slot * 1.45) * (0.52 + 0.12 * Double(min(count, 5) - 1)), leaf: accent.mix(with: i.isMultiple(of: 2) ? .white : .black, by: 0.12), trunk: Color(hex: "#8A6A4F"))
                } else {
                    context.fill(Path(ellipseIn: CGRect(x: foot.x - 3, y: foot.y - 5, width: 6, height: 5)), with: .color(accent.opacity(0.5)))
                }
            }
        }
    }
}
