import SwiftUI
import TageshainCore

/// Begrüßung nach dem Kaltstart: Der Himmel läuft im Zeitraffer bis zur aktuellen Stunde, dazu bewegt sich ein Motiv passend zur Tageszeit.
/// Am Ende öffnet sich das Bild von Sonne oder Mond aus und gibt die App frei.
struct LaunchView: View {
    /// Gesetzt, wenn die Szene nur aus den Einstellungen heraus angesehen wird.
    var preview: DayScene?
    let onFinish: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.scenePhase) private var phase
    @State private var start: Date?
    @State private var opening = 0.0
    @State private var leaving = false

    private static let length = 2.9

    /// In Oberflächentests nur auf Wunsch, damit sie nicht warten müssen.
    static var isWanted: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return !arguments.contains("-uitest") || arguments.contains("-launch")
    }

    private var hour: Double { preview?.phase.sampleHour ?? Sky.hour(of: .now) }
    private var scene: DayScene { preview ?? DayScene(day: model.today, minute: TimeOfDay(.now).minutes) }

    private var greeting: String {
        guard !model.settings.locksApp, model.settings.hasOnboarded else { return "Tageshain" }
        guard preview != nil else { return model.greeting(at: .now) }
        return model.greeting(at: Calendar.current.startOfDay(for: .now).addingTimeInterval(hour * 3600))
    }

    var body: some View {
        let hour = hour, scene = scene, greeting = greeting
        GeometryReader { geo in
            let end = SceneView.landscape(hour: hour, accent: theme.accent(at: hour)).orb(geo.size)
            TimelineView(.animation) { context in
                let t = start.map { max(0, context.date.timeIntervalSince($0)) } ?? 0
                ZStack {
                    Color("LaunchBackground")
                    SceneView(scene: scene, hour: hour, accent: theme.accent(at: hour), t: t).opacity(Ease.out(t / 0.5))
                    title(greeting, hour: hour, t: t)
                }
            }
            .scaleEffect(1 + opening * 0.12, anchor: UnitPoint(x: end.x / max(geo.size.width, 1), y: end.y / max(geo.size.height, 1)))
            .mask { Opening(progress: opening, center: end).fill(style: FillStyle(eoFill: true)).blur(radius: opening > 0 ? 18 : 0).padding(opening > 0 ? 0 : -1) }
        }
        .ignoresSafeArea()
        // Ihre Farbe richtet sich nach Hell oder Dunkel, nicht nach dem Himmel der Szene.
        .statusBarHidden(!leaving)
        .allowsHitTesting(!leaving)
        .contentShape(.rect).onTapGesture { finish() }
        .accessibilityElement(children: .ignore).accessibilityLabel("Tageshain").accessibilityIdentifier("launch")
        .task(id: phase) { if phase == .active { await run() } }
    }

    private func title(_ greeting: String, hour: Double, t: Double) -> some View {
        let isDark = Sky.isDark(hour)
        let color = isDark ? Color.white : theme.accent(at: hour).mix(with: .black, by: 0.3)
        let shown = Ease.out((t - 0.75) / 0.7)
        return VStack(spacing: 20) {
            GrowingLogo(ring: Ease.inOut((t - 0.1) / 1), leaves: Ease.overshoot((t - 0.4) / 0.9), color: color).frame(width: 124, height: 124)
            Text(verbatim: greeting)
                .font(.system(.title, design: .rounded, weight: .bold)).multilineTextAlignment(.center)
                .foregroundStyle(isDark ? .white : Sky.text(hour))
                .opacity(shown).offset(y: (1 - shown) * 14).blur(radius: (1 - shown) * 5)
        }
        .padding(32)
        .background { Ellipse().fill((isDark ? Color.black : .white).opacity(isDark ? 0.22 : 0.4)).blur(radius: 46).opacity(shown) }
        .shadow(color: isDark ? .black.opacity(0.35) : .white.opacity(0.6), radius: 10)
        .offset(y: -40)
    }

    private func run() async {
        guard preview != nil || model.settings.appearance.launchAnimation, theme.animatesDecoration else { finish(); return }
        if start == nil { Haptics.play(.launch); start = .now }
        try? await Task.sleep(for: .seconds(Self.length))
        if !Task.isCancelled { finish() }
    }

    private func finish() {
        guard !leaving else { return }
        leaving = true
        if preview == nil { model.router.arrive() }
        withAnimation(theme.animatesDecoration ? .easeIn(duration: 0.6) : .easeOut(duration: 0.2)) { opening = 1 } completion: { onFinish() }
    }
}

/// Fläche mit einem wachsenden runden Loch.
private struct Opening: Shape {
    var progress: Double
    let center: CGPoint
    var animatableData: Double { get { progress } set { progress = newValue } }

    func path(in rect: CGRect) -> Path {
        var p = Path(rect.insetBy(dx: -60, dy: -60))
        guard progress > 0 else { return p }
        // Am Ende liegt auch die weiche Kante außerhalb des Bildes.
        let radius = progress * (hypot(rect.width, rect.height) + 60)
        p.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        return p
    }
}

/// Verläufe zwischen 0 und 1 für Bilder, die nur von der verstrichenen Zeit abhängen.
enum Ease {
    static func clamp(_ x: Double) -> Double { min(max(x, 0), 1) }
    static func out(_ x: Double) -> Double { 1 - pow(1 - clamp(x), 3) }
    static func inOut(_ x: Double) -> Double { let c = clamp(x); return c * c * (3 - 2 * c) }
    static func overshoot(_ x: Double) -> Double { let c = clamp(x) - 1; return 1 + 2.4 * c * c * c + 1.4 * c * c }
}

/// Zeichen der App, das sich zeichnen lässt.
private struct GrowingLogo: View {
    let ring: Double
    let leaves: Double
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            let line = StrokeStyle(lineWidth: s * 0.05, lineCap: .round)
            ZStack {
                Circle().trim(from: 0.04, to: 0.04 + 0.84 * ring).stroke(color.opacity(0.35), style: line).rotationEffect(.degrees(-90))
                Circle().trim(from: 0.04, to: 0.04 + 0.32 * ring).stroke(color, style: line).rotationEffect(.degrees(-90))
                Capsule().fill(color).frame(width: s * 0.035, height: s * 0.3).scaleEffect(y: leaves, anchor: .bottom).offset(y: s * 0.18)
                LeafShape().fill(color.gradient).frame(width: s * 0.32, height: s * 0.36).scaleEffect(leaves, anchor: .bottomLeading).rotationEffect(.degrees((1 - leaves) * -30), anchor: .bottomLeading).offset(x: s * 0.16, y: -s * 0.1)
                LeafShape().fill(color.opacity(0.75).gradient).frame(width: s * 0.26, height: s * 0.28).scaleEffect(leaves, anchor: .bottomLeading).rotationEffect(.degrees((1 - leaves) * -30), anchor: .bottomLeading).scaleEffect(x: -1).offset(x: -s * 0.13, y: s * 0.02)
            }
            .frame(width: geo.size.width, height: geo.size.height).opacity(ring == 0 ? 0 : 1)
        }
    }
}
