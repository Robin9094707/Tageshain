import SwiftUI
import TageshainCore

/// Wählt zufällig aus eigenen Möglichkeiten. Die Auswahl läuft langsam aus.
struct DecisionView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var new = ""
    @State private var highlight: Int?
    @State private var result: String?
    @State private var run: Task<Void, Never>?
    @FocusState private var isTyping: Bool
    private static let presets = [("Ja oder nein", ["Ja", "Nein"]), ("Münze", ["Kopf", "Zahl"]), ("Würfel", (1...6).map(String.init))]

    var body: some View {
        let options = model.settings.decisionOptions
        ScrollView {
            VStack(spacing: theme.spacing) {
                VStack(spacing: 8) {
                    Image(systemName: "dice.fill").font(.system(size: 40)).foregroundStyle(Color(hex: "#C4506A").gradient).symbolEffect(.bounce, value: result).accessibilityHidden(true)
                    Text(verbatim: highlight.flatMap { options.indices.contains($0) ? options[$0] : nil } ?? "Was soll es werden?")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6).frame(minHeight: 88).accessibilityIdentifier("decision")
                    Text(verbatim: result != nil ? "So machst du es." : run != nil ? "Moment …" : "Mindestens zwei Möglichkeiten eintragen").font(.subheadline).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity).card()
                Button { decide() } label: { Label(result == nil ? "Entscheiden" : "Noch einmal", systemImage: "sparkles").fontWeight(.semibold).frame(maxWidth: .infinity) }
                    .buttonStyle(.glassProminent).controlSize(.large).disabled(options.count < 2 || run != nil)
                VStack(alignment: .leading, spacing: 12) {
                    CardHeader(title: "Möglichkeiten", symbol: "list.bullet")
                    ForEach(Array(options.enumerated()), id: \.offset) { i, option in
                        HStack {
                            Text(verbatim: option).font(.body.weight(highlight == i ? .bold : .regular))
                            Spacer()
                            Button("\(option) entfernen", systemImage: "xmark.circle.fill") { set(options.enumerated().filter { $0.offset != i }.map(\.element)) }.labelStyle(.iconOnly).foregroundStyle(.tertiary).buttonStyle(.plain).disabled(run != nil)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 9).background(theme.accent.opacity(highlight == i ? 0.25 : 0.06), in: .rect(cornerRadius: 14, style: .continuous))
                    }
                    HStack {
                        TextField("Möglichkeit hinzufügen", text: $new).focused($isTyping).submitLabel(.done).onSubmit { add(options); isTyping = !new.isEmpty }.accessibilityIdentifier("option")
                        Button("Hinzufügen", systemImage: "plus.circle.fill") { add(options) }.labelStyle(.iconOnly).font(.title2).disabled(new.trimmingCharacters(in: .whitespaces).isEmpty)
                    }.disabled(run != nil)
                    ScrollView(.horizontal) { HStack { ForEach(Self.presets, id: \.0) { name, list in Button(name) { Haptics.play(.selection); set(list) }.buttonStyle(.bordered).buttonBorderShape(.capsule) } } }.scrollIndicators(.hidden).disabled(run != nil)
                }.card()
            }.padding(.horizontal).padding(.top, 8).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .animation(theme.animation, value: options)
        .themedBackground().navigationTitle("Entscheider").navigationBarTitleDisplayMode(.inline)
        .onDisappear { run?.cancel(); run = nil }
    }

    private func add(_ options: [String]) {
        let text = new.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, options.count < 20 else { return }
        set(options + [text])
        new = ""
        Haptics.play(.added)
    }

    private func set(_ options: [String]) {
        highlight = nil
        result = nil
        model.updateSettings { $0.decisionOptions = options }
    }

    private func decide() {
        let options = model.settings.decisionOptions
        guard options.count >= 2 else { return }
        isTyping = false
        result = nil
        let winner = Int.random(in: options.indices)
        run = Task {
            // Endet nach mindestens zwei Runden genau auf dem Gewinner.
            let steps = theme.animatesDecoration ? max(12, options.count * 2) / options.count * options.count + winner : 0
            for i in 0..<steps {
                highlight = i % options.count
                Haptics.play(.selection)
                try? await Task.sleep(for: .milliseconds(50 + Int(220 * pow(Double(i) / Double(steps), 3))))
                if Task.isCancelled { return }
            }
            highlight = winner
            result = options[winner]
            run = nil
            Haptics.play(.success)
            AccessibilityNotification.Announcement(options[winner]).post()
        }
    }
}
