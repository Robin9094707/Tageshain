import SwiftUI
import TageshainCore

/// Aus den Einstellungen abgeleitetes Erscheinungsbild.
struct Theme: Equatable {
    struct Palette: Equatable {
        var accentHex: String
        var light: [String]
        var dark: [String]
    }

    var appearance = AppearanceSettings()
    var reduceMotion = false
    /// Aktuelle Stunde für das Design „Tageszeit“ und die Darstellung „Nach Uhrzeit“.
    var hour = 12.0
    /// Verstecktes Extra: ruhige Blätter im Hintergrund.
    var showsNature = false

    /// Im Dunkeln etwas heller, damit Schrift und Symbole gut lesbar bleiben. „Mitternacht“ ist bereits dafür gemacht.
    var accent: Color {
        let base = accent(at: hour)
        guard appearance.theme != .midnight else { return base }
        let light = UIColor(base), dark = UIColor(base.mix(with: .white, by: 0.28))
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
    /// Akzent, wie er zu einer anderen Stunde aussieht; für Landschaften mit eigener Uhrzeit.
    func accent(at hour: Double) -> Color { Color(hex: Self.palette(for: appearance, hour: hour).accentHex) }
    var spacing: CGFloat { appearance.density == .compact ? 10 : 16 }
    var padding: CGFloat { appearance.density == .compact ? 12 : 18 }
    var glass: Glass { appearance.glass == .clear ? .clear : .regular }
    var animatesDecoration: Bool { appearance.animations && !reduceMotion }
    var animation: Animation? { animatesDecoration ? .smooth(duration: 0.45) : nil }
    var colorScheme: ColorScheme? {
        if appearance.theme == .midnight { return .dark }
        switch appearance.scheme {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        case .daytime: return DaytimePalette.isDark(at: TimeOfDay(minutes: Int(hour * 60)), from: appearance.darkFrom, until: appearance.darkUntil) ? .dark : .light
        }
    }

    /// Ohne Stunde die Tagesfassung; so bleiben zum Beispiel Widgets farblich ruhig.
    static func palette(for a: AppearanceSettings, hour: Double = 12) -> Palette {
        switch a.theme {
        case .original: Palette(accentHex: "#3E7D5A", light: ["#E3EEE4", "#F3F1E6"], dark: ["#10211A", "#0B120E"])
        case .morningDew: Palette(accentHex: "#3A86B8", light: ["#DDEFFA", "#FAFDFF"], dark: ["#0E1F2B", "#0A1116"])
        case .evening: Palette(accentHex: "#6C63C7", light: ["#E4E3F7", "#F3EEF9"], dark: ["#191A3B", "#120D20"])
        case .sunrise: Palette(accentHex: "#C96A1E", light: ["#FFE9D1", "#FFF7E3"], dark: ["#2B180C", "#170F08"])
        case .midnight: Palette(accentHex: "#63B58A", light: ["#000000", "#0A0F0D"], dark: ["#000000", "#0A0F0D"])
        case .minimal: Palette(accentHex: "#5A6B7B", light: ["#F2F2F7", "#F2F2F7"], dark: ["#000000", "#000000"])
        case .daytime:
            { let c = DaytimePalette.colors(hour: hour, strength: a.daytimeStrength, movesAccent: a.daytimeAccent); return Palette(accentHex: c.accent, light: c.light, dark: c.dark) }()
        case .custom: Palette(accentHex: a.accentHex, light: [a.backgroundHex, "#FBFBFB"], dark: ["#15191A", "#0B0D0D"])
        }
    }
}

extension EnvironmentValues {
    @Entry var theme = Theme()
    /// Eigene Farbe einer Karte auf der Startseite.
    @Entry var cardTint: Color?
}

struct ThemedBackground: View {
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = Theme.palette(for: theme.appearance, hour: theme.hour)
        let hexes = scheme == .dark ? palette.dark : palette.light
        let colors = hexes.map { Color(hex: $0) }
        LinearGradient(colors: theme.appearance.usesGradient ? colors : [colors[0], colors[0]], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay { if theme.showsNature { leaves } }
            .ignoresSafeArea()
    }

    private var leaves: some View {
        Canvas { context, size in
            let color = GraphicsContext.Shading.color(theme.accent.opacity(0.07))
            for (x, y, side, angle) in [(0.12, 0.2, 110.0, 20.0), (0.88, 0.36, 150, 160), (0.2, 0.62, 130, -40), (0.82, 0.86, 180, 70)] {
                var c = context
                c.translateBy(x: size.width * x, y: size.height * y)
                c.rotate(by: .degrees(angle))
                c.fill(LeafShape().path(in: CGRect(x: -side / 2, y: -side / 2, width: side, height: side)), with: color)
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}

extension View {
    func themedBackground() -> some View { background { ThemedBackground() } }

    /// Listen und Formulare auf dem Verlauf darstellen.
    func themedForm() -> some View { scrollContentBackground(.hidden).themedBackground() }

    /// Karte im Inhaltsbereich: ruhige, deckende Fläche. Glas bleibt der Bedienebene vorbehalten.
    func card() -> some View { modifier(CardModifier()) }

}

struct CardModifier: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.cardTint) private var tint
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        content
            .padding(theme.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { if let tint { shape.fill(LinearGradient(colors: [tint.opacity(0.2), tint.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing)) } else if !theme.appearance.cardHex.isEmpty { shape.fill(Color(hex: theme.appearance.cardHex).opacity(0.16)) } }
            .background(shape.fill(Color(.secondarySystemGroupedBackground)).shadow(color: .black.opacity(0.06), radius: 12, y: 5))
            .overlay {
                // Feine Lichtkante oben, wie bei Glas.
                shape.strokeBorder(contrast == .increased ? AnyShapeStyle(.primary.opacity(0.5)) : AnyShapeStyle(LinearGradient(colors: [.white.opacity(scheme == .dark ? 0.16 : 0.9), .primary.opacity(0.05)], startPoint: .top, endPoint: .bottom)), lineWidth: 1)
            }
    }
}

struct CardHeader: View {
    let title: String
    let symbol: String
    var color: Color?
    @Environment(\.theme) private var theme
    @Environment(\.cardTint) private var tint
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle((color ?? tint ?? theme.accent).mix(with: .white, by: scheme == .dark ? 0.3 : 0))
            .accessibilityAddTraits(.isHeader)
    }
}

struct SymbolBadge: View {
    let symbol: String
    let color: Color
    @ScaledMetric private var size = 34

    var body: some View {
        Image(systemName: symbol)
            .font(.body.weight(.semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.16), in: Circle())
            .accessibilityHidden(true)
    }
}

struct ProgressRing: View {
    let value: Double
    var color: Color
    var width: CGFloat = 8
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: width)
            Circle().trim(from: 0, to: min(max(value, 0), 1))
                .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(theme.animation, value: value)
        }
        .padding(width / 2)
        .accessibilityElement()
        .accessibilityLabel("Fortschritt")
        .accessibilityValue(Text(value, format: .percent.precision(.fractionLength(0))))
    }
}

struct EmptyHint: View {
    let title: LocalizedStringKey
    let symbol: String
    let text: LocalizedStringKey
    var actionTitle: LocalizedStringKey?
    var action: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: { Text(text) } actions: {
            if let actionTitle, let action { Button(actionTitle, action: action).buttonStyle(.glassProminent) }
        }
    }
}

/// Auswahl aus Farbfeldern plus freier Farbe.
struct ColorField: View {
    let title: LocalizedStringKey
    @Binding var hex: String
    static let swatches = ["#3E7D5A", "#2F8F9D", "#3B6FB5", "#6C63C7", "#7A5BB0", "#C4506A", "#C07A2C", "#E8A33D", "#8A6A4F", "#5A6B7B"]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ColorPicker(title, selection: Binding(get: { Color(hex: hex) }, set: { hex = $0.hexString }), supportsOpacity: false)
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(Self.swatches, id: \.self) { swatch in
                        Button { hex = swatch } label: {
                            Circle().fill(Color(hex: swatch)).frame(width: 30, height: 30)
                                .overlay { if hex == swatch { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white) } }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Farbe \((Self.swatches.firstIndex(of: swatch) ?? 0) + 1)")
                        .accessibilityAddTraits(hex == swatch ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }
}

extension Color {
    var hexString: String {
        let c = resolve(in: EnvironmentValues())
        func byte(_ v: Float) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(c.red), byte(c.green), byte(c.blue))
    }
}

struct SymbolField: View {
    @Binding var symbol: String
    static let symbols = ["checklist", "star.fill", "heart.fill", "house.fill", "briefcase.fill", "cart.fill", "book.fill", "graduationcap.fill",
                          "phone.fill", "envelope.fill", "calendar", "alarm.fill", "bell.fill", "sunrise.fill", "sun.max.fill", "moon.stars.fill",
                          "leaf.fill", "tree.fill", "drop.fill", "flame.fill", "trash.fill", "arrow.3.trianglepath", "washer.fill", "shower.fill",
                          "bed.double.fill", "fork.knife", "cup.and.saucer.fill", "pills.fill", "cross.case.fill", "figure.walk", "figure.run", "dumbbell.fill",
                          "bicycle", "car.fill", "tram.fill", "airplane", "beach.umbrella.fill", "gift.fill", "birthday.cake.fill", "music.note",
                          "gamecontroller.fill", "paintbrush.fill", "camera.fill", "pawprint.fill", "person.2.fill", "bubble.left.and.bubble.right.fill", "creditcard.fill", "key.fill"]

    var body: some View {
        NavigationLink {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 56))], spacing: 14) {
                    ForEach(Self.symbols, id: \.self) { name in
                        Button { symbol = name } label: {
                            Image(systemName: name).font(.title2).frame(width: 52, height: 52)
                                .background(symbol == name ? AnyShapeStyle(.tint.opacity(0.25)) : AnyShapeStyle(.quaternary.opacity(0.5)), in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(name.replacingOccurrences(of: ".fill", with: "").replacingOccurrences(of: ".", with: " "))
                        .accessibilityAddTraits(symbol == name ? .isSelected : [])
                    }
                }.padding()
            }
            .navigationTitle("Symbol").themedBackground()
        } label: { LabeledContent("Symbol") { Image(systemName: symbol) } }
    }
}

/// Wochentagsauswahl (ISO, Montag zuerst).
struct WeekdayPicker: View {
    @Binding var selection: Set<Int>

    var body: some View {
        HStack(spacing: 6) {
            ForEach(1...7, id: \.self) { day in
                let isOn = selection.contains(day)
                Button {
                    if isOn { selection.remove(day) } else { selection.insert(day) }
                } label: {
                    Text(verbatim: GermanText.shortWeekday(day))
                        .font(.footnote.weight(.semibold)).minimumScaleFactor(0.6).lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                        .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary.opacity(0.6)), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(GermanText.weekday(day))
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

/// Gibt beim Drücken sanft nach.
struct SoftButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && theme.animatesDecoration ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.smooth(duration: 0.28), value: configuration.isPressed)
    }
}
extension ButtonStyle where Self == SoftButtonStyle { static var soft: SoftButtonStyle { SoftButtonStyle() } }

/// Karten tauchen beim Scrollen weich auf.
private struct GentleScroll: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View {
        let moves = theme.animatesDecoration
        content.scrollTransition(.interactive.threshold(.visible(0.05))) { view, phase in
            view.scaleEffect(moves && !phase.isIdentity ? 0.96 : 1).opacity(moves && !phase.isIdentity ? 0.5 : 1)
        }
    }
}
extension View { func gentleScroll() -> some View { modifier(GentleScroll()) } }

/// Runde Glastaste zum Hinzufügen in der Bedienebene.
struct FloatingAddButton: View {
    let label: LocalizedStringKey
    let action: () -> Void
    @State private var taps = 0
    var body: some View {
        Button { taps += 1; Haptics.play(.tap); action() } label: {
            Image(systemName: "plus").symbolEffect(.rotate, value: taps).font(.title2.weight(.semibold)).frame(width: 34, height: 34)
        }
        .buttonStyle(.glassProminent).buttonBorderShape(.circle)
        .padding(20)
        .accessibilityLabel(label)
        .accessibilityIdentifier("add")
    }
}
