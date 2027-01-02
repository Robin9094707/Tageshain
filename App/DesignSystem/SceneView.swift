import SwiftUI
import TageshainCore

/// Ganzes Bild einer Szene zu einem Zeitpunkt `t` in Sekunden. Der Himmel holt in den ersten zwei Sekunden einige Stunden auf.
struct SceneView: View {
    let scene: DayScene
    let hour: Double
    let accent: Color
    let t: Double

    static func landscape(hour: Double, accent: Color) -> Landscape {
        Landscape(hour: hour, accent: accent, hills: 0.32, travels: true, path: 0.14...0.86, orbScale: 1.7)
    }

    var body: some View {
        let now = hour - 2.4 * (1 - Ease.inOut(t / 2.1))
        let landscape = Self.landscape(hour: now, accent: accent)
        landscape.overlay { MotifCanvas(motif: scene.motif, hour: now, accent: accent, t: t) { landscape.orb($0) } }
    }
}

/// Belebt den Kopf der Startseite nach jedem Ankommen für einige Sekunden und kommt dann zur Ruhe, um Strom zu sparen.
struct LivingSky: View {
    let hour: Double
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.scenePhase) private var phase
    @State private var start: Date?

    private static let length = 12.0

    var body: some View {
        ZStack {
            if let start, theme.animatesDecoration {
                let scene = DayScene(day: model.today, minute: TimeOfDay(start).minutes, hour: hour)
                TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                    let t = max(0, context.date.timeIntervalSince(start))
                    MotifCanvas(motif: scene.motif, hour: hour, accent: theme.accent(at: hour), t: t) {
                        Landscape(hour: hour, accent: .clear, hills: 0.38, travels: true).orb($0)
                    }
                    .opacity(0.85 * Ease.inOut(t / 1.2) * Ease.inOut((Self.length - t) / 2.5))
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
        .task(id: Run(arrivals: model.router.arrivals, isVisible: phase == .active && model.router.tab == .today)) {
            start = nil
            guard phase == .active, model.router.tab == .today, theme.animatesDecoration else { return }
            start = .now
            try? await Task.sleep(for: .seconds(Self.length))
            if !Task.isCancelled { start = nil }
        }
    }

    private struct Run: Hashable { var arrivals: Int, isVisible: Bool }
}

/// Alle Begrüßungen zum Ansehen, nach Tageszeit geordnet.
struct SceneGallery: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                Text("Beim Start wählt Tageshain eine Szene passend zur Uhrzeit. Tippe auf ein Bild, um sie anzusehen.").font(.subheadline).foregroundStyle(.secondary)
                ForEach(DayPhase.allCases) { phase in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(verbatim: phase.title).font(.headline).accessibilityAddTraits(.isHeader)
                        HStack(alignment: .top, spacing: 10) { ForEach(phase.motifs, id: \.self) { tile(DayScene(phase: phase, motif: $0)) } }
                    }
                }
            }.padding(18)
        }
        .themedBackground().navigationTitle("Begrüßungen")
    }

    private func tile(_ scene: DayScene) -> some View {
        Button { Haptics.play(.tap); model.router.previewScene = scene } label: {
            VStack(spacing: 6) {
                SceneView(scene: scene, hour: scene.phase.sampleHour, accent: theme.accent(at: scene.phase.sampleHour), t: 2.2)
                    .frame(width: 300, height: 400).scaleEffect(0.36).frame(width: 108, height: 144)
                    .clipShape(.rect(cornerRadius: 18, style: .continuous))
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
                Text(verbatim: scene.motif.title).font(.caption).foregroundStyle(.primary).multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "\(scene.phase.title): \(scene.motif.title)")).accessibilityHint("Spielt die Begrüßung ab")
        .accessibilityIdentifier("scene-\(scene.id)")
    }
}
