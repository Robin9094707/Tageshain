import SwiftUI
import TageshainCore

/// Kurze Begrüßung nach dem Kaltstart: Der Zeitkreis schließt sich, die Blätter wachsen, dann öffnet sich der Tag.
struct LaunchView: View {
    let onFinish: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.scenePhase) private var phase
    @State private var ring = 0.0
    @State private var leaves = 0.0
    @State private var name = false
    @State private var leaving = false

    /// In Oberflächentests nur auf Wunsch, damit sie nicht warten müssen.
    static var isWanted: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return !arguments.contains("-uitest") || arguments.contains("-launch")
    }

    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()
            ThemedBackground().opacity(leaves)
            RadialGradient(colors: [theme.accent.opacity(0.28), .clear], center: .center, startRadius: 10, endRadius: 320)
                .scaleEffect(0.6 + leaves * 0.5).opacity(leaves).ignoresSafeArea()
            VStack(spacing: 22) {
                GrowingLogo(ring: ring, leaves: leaves, color: theme.accent).frame(width: 132, height: 132)
                Text(verbatim: model.settings.locksApp || !model.settings.hasOnboarded ? "Tageshain" : model.greeting(at: .now))
                    .font(.system(.title2, design: .rounded, weight: .semibold)).multilineTextAlignment(.center)
                    .opacity(name ? 1 : 0).offset(y: name ? 0 : 10)
            }
            .padding(32).scaleEffect(leaving ? 1.12 : 1)
        }
        .opacity(leaving ? 0 : 1).blur(radius: leaving ? 6 : 0)
        .contentShape(.rect).onTapGesture { finish() }
        .accessibilityElement(children: .ignore).accessibilityLabel("Tageshain").accessibilityIdentifier("launch")
        .task(id: phase) { if phase == .active { await run() } }
    }

    private func run() async {
        guard model.settings.appearance.launchAnimation, theme.animatesDecoration else { finish(); return }
        Haptics.play(.launch)
        withAnimation(.smooth(duration: 0.9)) { ring = 1 }
        withAnimation(.smooth(duration: 0.85, extraBounce: 0.16).delay(0.22)) { leaves = 1 }
        withAnimation(.smooth(duration: 0.6).delay(0.5)) { name = true }
        try? await Task.sleep(for: .milliseconds(1550))
        if !Task.isCancelled { finish() }
    }

    private func finish() {
        guard !leaving else { return }
        model.router.arrive()
        withAnimation(.smooth(duration: 0.45)) { leaving = true } completion: { onFinish() }
    }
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
