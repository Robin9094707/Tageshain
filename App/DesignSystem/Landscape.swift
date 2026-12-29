import SwiftUI
import TageshainCore

/// Tageszeit der gezeichneten Landschaft.
enum DayPhase: CaseIterable {
    case dawn, day, dusk, night

    init(hour: Double) {
        switch hour {
        case 5..<9.5: self = .dawn
        case 9.5..<16.5: self = .day
        case 16.5..<20.5: self = .dusk
        default: self = .night
        }
    }

    var sky: [Color] {
        switch self {
        case .dawn: [Color(hex: "#F9D9B8"), Color(hex: "#FBEBD3"), Color(hex: "#F4C9A6")]
        case .day: [Color(hex: "#A9D5EE"), Color(hex: "#D3EAF3"), Color(hex: "#F1F6EA")]
        case .dusk: [Color(hex: "#3F3D72"), Color(hex: "#8A5C8C"), Color(hex: "#E79A77")]
        case .night: [Color(hex: "#0C1630"), Color(hex: "#1D2C52"), Color(hex: "#38507A")]
        }
    }

    var isDark: Bool { self == .dusk || self == .night }
    var text: Color { isDark ? .white : Color(hex: "#1D2A23") }
    var shade: Double { switch self { case .dawn: 0.05; case .day: 0; case .dusk: 0.35; case .night: 0.6 } }
}

/// Hügellandschaft mit Sonne oder Mond. Reine Zeichnung ohne Bilddateien.
struct Landscape: View {
    let hour: Double
    /// Anteil der Höhe, den die Hügel einnehmen.
    var hills = 0.42
    /// 0 = Gestirn unter dem Horizont, 1 = an seinem Platz.
    var rise = 1.0
    /// Feste Stelle für die Sonne; sonst wandert sie mit der Uhrzeit.
    var orbAt: UnitPoint?
    var showsTrees = true
    @Environment(\.theme) private var theme

    var body: some View {
        let phase = DayPhase(hour: hour)
        GeometryReader { geo in
            let size = geo.size
            let horizon = size.height * (1 - hills)
            ZStack {
                LinearGradient(colors: phase.sky, startPoint: .top, endPoint: .bottom)
                if phase == .night { stars(horizon) }
                orb(phase).position(x: (orbAt?.x ?? CGFloat(orbX)) * size.width, y: horizon * ((orbAt?.y ?? 0.62) + CGFloat(1 - rise) * 0.7) + 6)
                hill(size, top: horizon, wave: 0.10, shift: 0.4, tone: 0.42, phase)
                if showsTrees { trees(size, top: horizon + size.height * hills * 0.26, phase) }
                hill(size, top: horizon + size.height * hills * 0.26, wave: 0.12, shift: 2.3, tone: 0.72, phase)
                hill(size, top: horizon + size.height * hills * 0.55, wave: 0.09, shift: 4.4, tone: 1, phase)
            }
        }
        .clipped().allowsHitTesting(false).accessibilityHidden(true)
    }

    /// Die Sonne wandert von links nach rechts, der Mond steht rechts.
    private var orbX: Double { DayPhase(hour: hour) == .night ? 0.86 : 0.79 + min(max((hour - 5) / 15.5, 0), 1) * 0.1 }

    private func orb(_ phase: DayPhase) -> some View {
        let color: Color = switch phase { case .dawn: Color(hex: "#FFB35C"); case .day: Color(hex: "#FFD977"); case .dusk: Color(hex: "#FFC08A"); case .night: Color(hex: "#F4F1DE") }
        return ZStack {
            Circle().fill(RadialGradient(colors: [color.opacity(0.5), color.opacity(0)], center: .center, startRadius: 12, endRadius: 64)).frame(width: 128, height: 128)
            if phase == .night { Image(systemName: "moon.fill").font(.system(size: 34)).foregroundStyle(color) } else { Circle().fill(color).frame(width: 42, height: 42) }
        }
    }

    private func stars(_ horizon: Double) -> some View {
        Canvas { context, size in
            for i in 0..<38 {
                let x = (Double(i) * 0.7549).truncatingRemainder(dividingBy: 1) * size.width
                let y = (Double(i) * 0.5698).truncatingRemainder(dividingBy: 1) * horizon
                let r = i.isMultiple(of: 5) ? 1.5 : 0.9
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(.white.opacity(i.isMultiple(of: 3) ? 0.9 : 0.5)))
            }
        }
    }

    private func color(_ tone: Double, _ phase: DayPhase) -> Color {
        theme.accent.mix(with: phase.sky[1], by: (1 - tone) * 0.8).mix(with: .black, by: phase.shade * tone)
    }

    /// Höhe der Hügelkante an der Stelle `x` (0 bis 1).
    private func crest(_ x: Double, _ size: CGSize, top: Double, wave: Double, shift: Double) -> Double {
        let height = size.height * hills * wave * 2
        return top + sin(x * 4.6 + shift) * height + sin(x * 9 + shift) * height * 0.25
    }

    private func hill(_ size: CGSize, top: Double, wave: Double, shift: Double, tone: Double, _ phase: DayPhase) -> some View {
        Path { p in
            p.move(to: CGPoint(x: 0, y: size.height))
            for step in 0...40 {
                let x = Double(step) / 40
                p.addLine(to: CGPoint(x: x * size.width, y: crest(x, size, top: top, wave: wave, shift: shift)))
            }
            p.addLine(to: CGPoint(x: size.width, y: size.height))
            p.closeSubpath()
        }.fill(LinearGradient(colors: [color(tone, phase), color(tone, phase).mix(with: .black, by: 0.12)], startPoint: .top, endPoint: .bottom))
    }

    private func trees(_ size: CGSize, top: Double, _ phase: DayPhase) -> some View {
        Canvas { context, _ in
            for (x, scale) in [(0.27, 0.75), (0.35, 1.15), (0.44, 0.85), (0.62, 1.0), (0.69, 0.7)] {
                let h = size.height * hills * 0.26 * scale
                TreeDrawing.draw(in: &context, at: CGPoint(x: size.width * x, y: crest(x, size, top: top, wave: 0.12, shift: 2.3) + h * 0.12), height: h, leaf: color(0.9, phase).mix(with: .black, by: 0.1), trunk: Color(hex: "#6E523A").mix(with: .black, by: phase.shade))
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
