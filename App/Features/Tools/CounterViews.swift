import SwiftUI
import TageshainCore

struct CounterListView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var editing: TallyCounter?

    var body: some View {
        let counters = model.counters.sorted { ($0.createdAt, $0.title) < ($1.createdAt, $1.title) }
        Group {
            if counters.isEmpty {
                EmptyHint(title: "Was möchtest du zählen?", symbol: "plusminus", text: "Gläser Wasser, Bahnen im Schwimmbad oder Punkte beim Spielen. Auf Wunsch beginnt ein Zähler jeden Tag neu.", actionTitle: "Ersten Zähler anlegen", action: add).frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: theme.spacing) { ForEach(counters) { CounterCard(counter: $0) { editing = $0 } } }.padding(.horizontal).padding(.top, 8).padding(.bottom, 100)
                }
                .overlay(alignment: .bottomTrailing) { FloatingAddButton(label: "Zähler hinzufügen", action: add) }
            }
        }
        .animation(theme.animation, value: counters.map(\.id))
        .frame(maxWidth: .infinity).themedBackground().navigationTitle("Zähler").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { CounterEditor(counter: $0) }
    }

    private func add() {
        var c = TallyCounter()
        c.createdAt = .now
        editing = c
    }
}

private struct CounterCard: View {
    let counter: TallyCounter
    let onEdit: (TallyCounter) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        let value = counter.value(on: model.today), color = Color(hex: counter.colorHex)
        VStack(spacing: 14) {
            Button { onEdit(counter) } label: {
                HStack(spacing: 12) {
                    SymbolBadge(symbol: counter.symbol, color: color)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: counter.title).font(.headline)
                        let details = [counter.goal.map { value >= $0 ? "Ziel \($0) erreicht" : "Ziel \($0)" }, counter.resetsDaily ? "beginnt täglich neu" : nil].compactMap { $0 }
                        if !details.isEmpty { Text(verbatim: details.joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary) }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "slider.horizontal.3").foregroundStyle(.tertiary)
                }.contentShape(.rect)
            }.buttonStyle(.soft).accessibilityHint("Bearbeiten")
            HStack {
                step("minus", -1, "\(counter.title) verringern").disabled(value == 0)
                Spacer()
                Text(verbatim: "\(value)").font(.system(size: 56, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText(value: Double(value))).lineLimit(1).minimumScaleFactor(0.5)
                    .accessibilityLabel("Stand").accessibilityValue("\(value)").accessibilityIdentifier("counter-value")
                Spacer()
                step("plus", 1, "\(counter.title) erhöhen")
            }
            if let goal = counter.goal, goal > 0 { ProgressView(value: Double(min(value, goal)), total: Double(goal)).tint(color).animation(theme.animation, value: value) }
        }
        .environment(\.cardTint, nil).card()
    }

    private func step(_ symbol: String, _ by: Int, _ label: String) -> some View {
        Button {
            var c = counter
            let before = c.value(on: model.today)
            c.add(by, on: model.today)
            let reached = c.goal.map { before < $0 && c.count >= $0 } ?? false
            withAnimation(theme.animation) { model.save(c) }
            Haptics.play(reached ? .success : .tap)
        } label: { Image(systemName: symbol).font(.title.weight(.semibold)).frame(width: 64, height: 64) }
            .buttonStyle(.plain).foregroundStyle(Color(hex: counter.colorHex)).glassEffect(theme.glass.interactive(), in: .circle).accessibilityLabel(label)
    }
}

private struct CounterEditor: View {
    @State var counter: TallyCounter
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let exists = model.counters.contains { $0.id == counter.id }
        EditorFrame(title: exists ? "Zähler" : "Neuer Zähler", canSave: !counter.title.trimmingCharacters(in: .whitespaces).isEmpty, onSave: { model.save(counter) }) {
            Section { TextField("Zum Beispiel Gläser Wasser", text: $counter.title).accessibilityIdentifier("title") }
            Section {
                Toggle("Jeden Tag neu beginnen", isOn: Binding(get: { counter.resetsDaily }, set: { on in
                    // Der sichtbare Stand bleibt beim Umschalten stehen.
                    counter.count = counter.value(on: model.today)
                    counter.day = model.today
                    counter.resetsDaily = on
                }))
                Toggle("Ziel", isOn: $counter.goal.isPresent(default: 8))
                if counter.goal != nil { Stepper("Ziel: \(counter.goal ?? 8)", value: $counter.goal.unwrapped(or: 8), in: 1...10_000) }
            }
            Section("Darstellung") {
                SymbolField(symbol: $counter.symbol)
                ColorField(title: "Farbe", hex: $counter.colorHex)
            }
            if exists {
                Section {
                    Button("Auf null setzen", systemImage: "arrow.counterclockwise") { counter.count = 0; counter.day = model.today; Haptics.play(.tap) }.disabled(counter.value(on: model.today) == 0)
                    Button("Zähler löschen", systemImage: "trash", role: .destructive) { model.delete(counter); dismiss() }
                }
            }
        }
    }
}
