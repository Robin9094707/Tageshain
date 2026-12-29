import SwiftUI
import TageshainCore

extension AppModel {
    func newCommitment() -> Commitment {
        var c = Commitment()
        c.startDay = today
        return c
    }

    func commitmentsDue(on day: Day) -> [Commitment] {
        let calendar = workCalendar
        return commitments.filter { $0.state(on: day, calendar: calendar) != .notDue }.sorted { ($0.time, $0.title) < ($1.time, $1.title) }
    }
}

struct CommitmentCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        let due = model.commitmentsDue(on: model.today)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                CardHeader(title: "Dranbleiben", symbol: "checkmark.seal.fill")
                Spacer()
                Button("Vorhaben hinzufügen", systemImage: "plus.circle.fill") { Haptics.play(.tap); model.router.sheet = .commitment(model.newCommitment()) }.labelStyle(.iconOnly).font(.title3)
            }
            if due.isEmpty {
                Text(model.commitments.isEmpty ? "Etwas, das du regelmäßig schaffen möchtest? Tageshain fragt freundlich nach." : "Heute steht nichts an.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(due) { CommitmentRow(item: $0) }
        }
        .animation(theme.animation, value: due)
        .card()
    }
}

struct CommitmentRow: View {
    let item: Commitment
    @Environment(AppModel.self) private var model

    var body: some View {
        let state = item.state(on: model.today, calendar: model.workCalendar)
        let color = Color(hex: item.colorHex)
        Button { Haptics.play(.tap); model.router.preview = ContentTarget(kind: .commitment, id: item.id, day: model.today) } label: {
            HStack(spacing: 14) {
                Image(systemName: state == .done ? "checkmark" : item.symbol).font(.body.weight(.bold)).foregroundStyle(state == .done ? .white : color)
                    .contentTransition(.symbolEffect(.replace)).frame(width: 40, height: 40)
                    .background(state == .done ? AnyShapeStyle(color.gradient) : AnyShapeStyle(color.opacity(0.16)), in: .circle).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: item.title).font(.body.weight(.semibold))
                    Text(verbatim: text(state)).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if state == .open { Text("Bestätigen").font(.subheadline.weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 12).padding(.vertical, 7).background(color.mix(with: .black, by: 0.12), in: .capsule).fixedSize() }
            }.contentShape(.rect)
        }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }

    private func text(_ state: Commitment.State) -> String {
        switch state {
        case .done: "Geschafft"
        case .skipped: "Heute nicht"
        case .open: item.snoozedUntil.flatMap { $0 > .now ? "Fragt wieder um \(TimeOfDay($0).text) Uhr" : nil } ?? "Heute, \(item.time.text) Uhr"
        case .notDue: "Heute frei"
        }
    }
}

struct CommitmentListView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.commitments.isEmpty {
                EmptyHint(title: "Woran möchtest du dranbleiben?", symbol: "checkmark.seal", text: "Zum Beispiel duschen, lüften oder spazieren gehen. Du bestimmst die Tage, und Tageshain fragt nach, bis du antwortest.", actionTitle: "Erstes Vorhaben anlegen") { add() }.frame(maxHeight: .infinity)
            } else {
                List {
                    Section { ForEach(model.commitments.sorted { ($0.time, $0.title) < ($1.time, $1.title) }) { c in
                        Button { model.router.sheet = .commitment(c) } label: { CommitmentOverview(item: c) }.buttonStyle(.plain)
                            .swipeActions { Button("Löschen", systemImage: "trash", role: .destructive) { model.delete(c) } }
                            .swipeActions(edge: .leading) { Button(c.isPaused ? "Fortsetzen" : "Pausieren", systemImage: c.isPaused ? "play" : "pause") { var copy = c; copy.isPaused.toggle(); model.save(copy); Haptics.play(.toggle) }.tint(.orange) }
                    } } footer: { Text("Es gibt keine Serien und keine Strafen. Ein Tag Pause ist völlig in Ordnung.") }
                }.scrollContentBackground(.hidden).contentMargins(.bottom, 80)
                    .overlay(alignment: .bottomTrailing) { FloatingAddButton(label: "Vorhaben hinzufügen", action: add) }
            }
        }
        .frame(maxWidth: .infinity).themedBackground().navigationTitle("Dranbleiben").navigationBarTitleDisplayMode(.inline)
    }

    private func add() { model.router.sheet = .commitment(model.newCommitment()) }
}

/// Zeile mit den letzten sieben Tagen.
private struct CommitmentOverview: View {
    let item: Commitment
    @Environment(AppModel.self) private var model

    var body: some View {
        let today = model.today, calendar = model.workCalendar
        let color = Color(hex: item.colorHex)
        let tally = item.tally(in: today.adding(-27)...today, today: today, calendar: calendar)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                SymbolBadge(symbol: item.symbol, color: color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: item.title).font(.headline)
                    Text(verbatim: item.isPaused ? "Pausiert" : "\(item.recurrence.summary(start: item.startDay)), \(item.time.text) Uhr").font(.footnote).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 0) {
                ForEach(-6...0, id: \.self) { offset in
                    let day = today.adding(offset)
                    let state = item.state(on: day, calendar: calendar)
                    VStack(spacing: 4) {
                        ZStack {
                            Circle().fill(state == .done ? AnyShapeStyle(color.gradient) : AnyShapeStyle(color.opacity(state == .notDue ? 0.05 : 0.16)))
                            if state == .done { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white) }
                            if state == .skipped { Image(systemName: "minus").font(.caption.bold()).foregroundStyle(color) }
                        }.frame(width: 28, height: 28)
                        Text(verbatim: GermanText.shortWeekday(day.weekday)).font(.caption2).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity)
                }
            }.accessibilityHidden(true)
            if tally.done > 0 { Text(verbatim: "In den letzten vier Wochen \(tally.done) von \(tally.due) Mal geschafft").font(.footnote).foregroundStyle(.secondary) }
        }.padding(.vertical, 6).contentShape(.rect)
    }
}

/// Bestätigung je nach Einstellung: antippen, gedrückt halten oder einen Satz eintippen.
struct CommitmentConfirmView: View {
    let commitmentID: UUID
    let day: Day
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var progress = 0.0
    @State private var holding: Task<Void, Never>?
    @State private var isWrong = false
    @FocusState private var isFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                if let c = model.commitments.first(where: { $0.id == commitmentID }) { content(c).padding() }
            }
            .scrollBounceBehavior(.basedOnSize).themedBackground()
            .navigationTitle("Dranbleiben").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { dismiss() } }
            }
        }
        .presentationDetents([.large]).presentationCornerRadius(34)
        .onDisappear { holding?.cancel() }
    }

    @ViewBuilder
    private func content(_ c: Commitment) -> some View {
        let color = Color(hex: c.colorHex)
        let entry = c.entry(on: day)
        VStack(spacing: 24) {
            ZStack {
                Circle().stroke(color.opacity(0.16), lineWidth: 14)
                Circle().trim(from: 0, to: entry?.isDone == true ? 1 : progress).stroke(color.gradient, style: .init(lineWidth: 14, lineCap: .round)).rotationEffect(.degrees(-90))
                Image(systemName: entry?.isDone == true ? "checkmark" : c.symbol).font(.system(size: 64, weight: .semibold)).foregroundStyle(color)
                    .contentTransition(.symbolEffect(.replace)).scaleEffect(1 + progress * 0.18)
            }.frame(width: 200, height: 200).padding(.top, 12).accessibilityHidden(true)
            VStack(spacing: 6) {
                Text(verbatim: c.title).font(.largeTitle.bold()).multilineTextAlignment(.center)
                Text(verbatim: "\(GermanText.relative(day, today: model.today)), \(c.time.text) Uhr").foregroundStyle(.secondary)
            }
            if let entry {
                Text(entry.isDone ? "Geschafft. Gut gemacht!" : "Heute nicht. Das ist in Ordnung.").font(.title3.weight(.medium))
                Button("Antwort ändern", systemImage: "arrow.uturn.backward") { var copy = c; copy.clearAnswer(on: day); model.save(copy); progress = 0; Haptics.play(.tap) }.buttonStyle(.glass)
            } else {
                Text("Hast du es wirklich gemacht?").font(.title3.weight(.medium)).multilineTextAlignment(.center)
                confirmation(c, color)
                AdaptiveRow {
                    if day == model.today { Button { model.snoozeCommitment(c.id, minutes: 30); dismiss() } label: { Label("In 30 Min.", systemImage: "clock").frame(maxWidth: .infinity) } }
                    Button { finish(c, isDone: false) } label: { Label("Heute nicht", systemImage: "moon.zzz").frame(maxWidth: .infinity) }
                }.buttonStyle(.glass).controlSize(.large).lineLimit(1)
            }
            Button("Vorhaben bearbeiten") { dismiss(); Task { try? await Task.sleep(for: .seconds(0.6)); if model.router.sheet == nil { model.router.sheet = .commitment(c) } } }.font(.footnote)
        }
        .animation(theme.animation, value: entry)
    }

    @ViewBuilder
    private func confirmation(_ c: Commitment, _ color: Color) -> some View {
        switch c.confirmation {
        case .tap:
            Button { finish(c, isDone: true) } label: { Label("Ja, gemacht", systemImage: "checkmark").fontWeight(.semibold).frame(maxWidth: .infinity) }.buttonStyle(.glassProminent).tint(color).controlSize(.extraLarge)
        case .hold:
            Text(progress > 0 ? "Weiter halten …" : "Zum Bestätigen gedrückt halten").font(.headline).foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 58)
                .background { ZStack(alignment: .leading) { color.mix(with: .black, by: 0.3); GeometryReader { geo in color.mix(with: .black, by: 0.05).frame(width: geo.size.width * progress) } } }
                .clipShape(.capsule).scaleEffect(progress > 0 ? 0.97 : 1).contentShape(.capsule)
                .gesture(DragGesture(minimumDistance: 0).onChanged { _ in if holding == nil { hold(c) } }.onEnded { _ in release() })
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityIdentifier("hold")
                .accessibilityAction { finish(c, isDone: true) }
        case .phrase:
            VStack(spacing: 12) {
                Text(verbatim: "Tippe ab: „\(c.requiredPhrase)“").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                TextField("Dein Satz", text: $input, axis: .vertical).focused($isFocused).textFieldStyle(.plain).padding(14).background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 16)).accessibilityIdentifier("phrase")
                if isWrong { Text("Das passt noch nicht ganz.").font(.footnote).foregroundStyle(.orange) }
                Button {
                    if WakeChallenge.matches(input, c.requiredPhrase) { isFocused = false; finish(c, isDone: true) } else { isWrong = true; Haptics.play(.warning) }
                } label: { Label("Bestätigen", systemImage: "checkmark").fontWeight(.semibold).frame(maxWidth: .infinity) }.buttonStyle(.glassProminent).tint(color).controlSize(.extraLarge).disabled(input.isEmpty)
            }
        }
    }

    private func hold(_ c: Commitment) {
        holding = Task {
            let start = Date.now
            var step = 0
            while !Task.isCancelled {
                let p = min(Date.now.timeIntervalSince(start) / 3, 1)
                withAnimation(.linear(duration: 0.05)) { progress = p }
                if Int(p * 12) > step { step = Int(p * 12); Haptics.play(.hold(p)) }
                if p >= 1 { finish(c, isDone: true); return }
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
    }

    private func release() {
        holding?.cancel()
        holding = nil
        if progress < 1 { withAnimation(theme.animation) { progress = 0 } }
    }

    private func finish(_ c: Commitment, isDone: Bool) {
        model.answer(c.id, on: day, isDone: isDone)
        Task { try? await Task.sleep(for: .seconds(isDone ? 0.9 : 0.4)); dismiss() }
    }
}

struct CommitmentEditor: View {
    @State var item: Commitment
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private static let ideas = [("Duschen", "shower.fill", "#2F8F9D"), ("Zähne putzen", "mouth.fill", "#3B6FB5"), ("Lüften", "wind", "#5A6B7B"), ("Spazieren gehen", "figure.walk", "#3E7D5A"), ("Wasser trinken", "drop.fill", "#3B6FB5"), ("Aufräumen", "house.fill", "#C07A2C")]
    private var exists: Bool { model.commitments.contains { $0.id == item.id } }

    var body: some View {
        EditorFrame(title: exists ? "Vorhaben bearbeiten" : "Neues Vorhaben", canSave: !item.title.trimmingCharacters(in: .whitespaces).isEmpty, onSave: save) {
            Section {
                TextField("Was möchtest du schaffen?", text: $item.title).accessibilityIdentifier("title")
                if !exists {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(Self.ideas, id: \.0) { title, symbol, color in
                                Button { item.title = title; item.symbol = symbol; item.colorHex = color; Haptics.play(.selection) } label: { Label(title, systemImage: symbol).font(.subheadline) }.buttonStyle(.bordered).buttonBorderShape(.capsule).tint(Color(hex: color))
                            }
                        }
                    }.scrollIndicators(.hidden)
                }
            }
            Section("Wann?") {
                RecurrenceEditor(rule: $item.recurrence, start: item.startDay)
                TimeField(title: "Uhrzeit", time: $item.time)
                Toggle("Im Urlaub pausieren", isOn: $item.pausesOnVacation)
            }
            Section {
                Stepper(item.repeats == 0 ? "Nur einmal erinnern" : "Noch \(item.repeats) Mal nachfragen", value: $item.repeats, in: 0...6)
                if item.repeats > 0 { Stepper("Alle \(item.repeatMinutes) Minuten", value: $item.repeatMinutes, in: 10...180, step: 10) }
                Toggle("Zeitkritisch (auch im Fokus)", isOn: $item.isTimeSensitive)
            } header: { Text("Nachfragen") } footer: { Text("Sobald du geantwortet hast, ist für den Tag Ruhe. „Heute nicht“ zählt auch als Antwort.") }
            Section {
                Picker("Bestätigen durch", selection: $item.confirmation) { ForEach(Commitment.Confirmation.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }
                if item.confirmation == .phrase { TextField("Eigener Satz, z. B. Ich habe wirklich geduscht", text: $item.phrase, axis: .vertical) }
            } header: { Text("Wirklich gemacht?") } footer: { Text(verbatim: item.confirmation.detail) }
            Section("Darstellung") {
                SymbolField(symbol: $item.symbol)
                ColorField(title: "Farbe", hex: $item.colorHex)
            }
            if exists {
                Section {
                    Toggle("Pausiert", isOn: $item.isPaused)
                    Button("Vorhaben löschen", systemImage: "trash", role: .destructive) { model.delete(item); dismiss() }
                }
            }
        }
    }

    private func save() {
        // Antworten, die während des Bearbeitens eingingen, bleiben erhalten.
        var c = item
        if let current = model.commitments.first(where: { $0.id == item.id }) { c.entries = current.entries; c.snoozedUntil = current.snoozedUntil } else {
            model.router.toast = Toast(symbol: c.symbol, title: c.title, text: "Tageshain fragt nach: \(c.recurrence.summary(start: c.startDay)), \(c.time.text) Uhr", colorHex: c.colorHex)
        }
        if !c.recurrence.repeats, c.startDay < model.today { c.startDay = model.today }
        model.save(c)
        Task { await model.notifications.requestAuthorization(); model.scheduleSync() }
    }
}
