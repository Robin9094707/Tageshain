import SwiftUI
import TageshainCore

/// Atempause: ruhige, geführte Atemübung. Es wird nichts gespeichert oder bewertet.
struct BreathingView: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var pattern = BreathPattern.all[0]
    @State private var minutes = 2
    @State private var startedAt: Date?
    @State private var isDone = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                if let startedAt { session(startedAt) } else { setup }
            }
            .padding().frame(maxWidth: .infinity, maxHeight: .infinity).themedBackground()
            .navigationTitle("Atempause").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { dismiss() } } }
        }
        .task(id: startedAt) {
            guard let startedAt else { return }
            UIApplication.shared.isIdleTimerDisabled = true
            defer { UIApplication.shared.isIdleTimerDisabled = false }
            try? await Task.sleep(until: .now + .seconds(max(0, pattern.length(minutes: minutes) - Date.now.timeIntervalSince(startedAt))))
            guard !Task.isCancelled else { return }
            Haptics.play(.success)
            self.startedAt = nil
            isDone = true
        }
    }

    private var setup: some View {
        ScrollView {
            VStack(spacing: 24) {
                BreathBlossom(fullness: 0.75).frame(width: 200, height: 200)
                VStack(spacing: 6) {
                    Text(isDone ? "Schön, dass du dir Zeit genommen hast." : "Ein Moment nur für dich").font(.title2.bold()).multilineTextAlignment(.center)
                    Text("Folge der Blüte: Sie öffnet sich beim Einatmen und schließt sich beim Ausatmen.").foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                VStack(spacing: 14) {
                    ForEach(BreathPattern.all) { p in
                        Button { pattern = p; Haptics.play(.selection) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) { Text(verbatim: p.title).font(.headline); Text(verbatim: p.detail).font(.footnote).foregroundStyle(.secondary) }
                                Spacer()
                                Image(systemName: p == pattern ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(p == pattern ? theme.accent : .secondary)
                            }.contentShape(.rect)
                        }.buttonStyle(.plain).accessibilityAddTraits(p == pattern ? .isSelected : [])
                    }
                    Divider()
                    Picker("Dauer", selection: $minutes) { ForEach([1, 2, 3, 5], id: \.self) { Text(verbatim: "\($0) Min.").tag($0) } }.pickerStyle(.segmented)
                }.card()
                Button { startedAt = .now } label: { Text("Beginnen").frame(maxWidth: .infinity) }.buttonStyle(.glassProminent).controlSize(.extraLarge)
                Text("Atme so, wie es sich angenehm anfühlt. Wird dir schwindelig, atme einfach normal weiter.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
        }.scrollIndicators(.hidden)
    }

    private func session(_ start: Date) -> some View {
        TimelineView(.animation(minimumInterval: theme.animatesDecoration ? nil : 0.5)) { context in
            let elapsed = context.date.timeIntervalSince(start)
            let moment = pattern.moment(at: elapsed)
            let length = pattern.length(minutes: minutes)
            VStack(spacing: 36) {
                Spacer()
                // Bei reduzierter Bewegung bleibt die Blüte stehen; Text und Zahl führen weiter.
                BreathBlossom(fullness: theme.animatesDecoration ? moment.fullness : 0.75).frame(width: 300, height: 300)
                    .overlay { Text(verbatim: "\(moment.remaining)").font(.system(size: 48, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(.white).shadow(radius: 4) }
                Text(verbatim: moment.step.title).font(.largeTitle.bold()).accessibilityAddTraits(.updatesFrequently)
                Spacer()
                ProgressView(value: min(elapsed, length), total: length).tint(theme.accent).accessibilityLabel("Fortschritt")
                Button("Beenden") { startedAt = nil }.foregroundStyle(Color.primary).buttonStyle(.glass).controlSize(.large)
            }
            .onChange(of: moment.index) { Haptics.play(.selection) }
        }
    }
}

/// Blüte aus acht Blättern, die sich mit `fullness` öffnet.
struct BreathBlossom: View {
    let fullness: Double
    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let open = 0.35 + fullness * 0.65
            ZStack {
                Circle().fill(RadialGradient(colors: [theme.accent.opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: size * 0.5)).scaleEffect(0.6 + fullness * 0.4)
                ForEach(0..<8, id: \.self) { i in
                    Ellipse().fill(LinearGradient(colors: [theme.accent.mix(with: .white, by: i.isMultiple(of: 2) ? 0.35 : 0.15), theme.accent], startPoint: .top, endPoint: .bottom).opacity(0.62))
                        .frame(width: size * 0.24, height: size * 0.42)
                        .offset(y: -size * 0.21 * open)
                        .rotationEffect(.degrees(Double(i) * 45 + fullness * 30))
                }
                Circle().fill(theme.accent.gradient).frame(width: size * 0.3)
            }
            .scaleEffect(0.62 + fullness * 0.38).frame(width: geo.size.width, height: geo.size.height)
        }.accessibilityHidden(true)
    }
}
