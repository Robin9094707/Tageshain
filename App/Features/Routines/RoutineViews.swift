import Charts
import SwiftUI
import TageshainCore

struct RoutineListView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let today = model.today
        let calendar = model.workCalendar
        List {
            if model.routines.isEmpty { Text("Routinen sind freiwillig. Starte mit einem Vorschlag oder lege eine eigene an.").foregroundStyle(.secondary) }
            ForEach(model.routines) { r in
                HStack(spacing: 14) {
                    SymbolBadge(symbol: r.symbol, color: Color(hex: r.colorHex))
                    Button { model.router.sheet = .routine(r) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: r.name).font(.headline)
                            Text(verbatim: "\(r.time(on: today).map { "\($0.text) Uhr" } ?? "Flexibel") · \(r.steps.count) Schritte · \(GermanText.duration(minutes: r.totalMinutes))").font(.subheadline).foregroundStyle(.secondary)
                            if let reason = r.pauseReason(on: today, calendar: calendar) { Text(verbatim: reason).font(.caption).foregroundStyle(.tint) }
                        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                    }.buttonStyle(.plain)
                    Button(r.run == nil ? "Starten" : "Fortsetzen", systemImage: "play.fill") { model.startRoutine(r.id); model.router.sheet = .runRoutine(r.id) }.labelStyle(.iconOnly).buttonStyle(.glass).disabled(r.steps.isEmpty)
                }
                .swipeActions { Button("Löschen", systemImage: "trash", role: .destructive) { model.delete(r) } }
                .contextMenu {
                    Button("Heute aussetzen", systemImage: "forward.end") { edit(r) { $0.skippedDays.insert(today) } }
                    Menu("Heute verschieben", systemImage: "clock") { ForEach([30, 60, 120], id: \.self) { m in
                        Button("+ \(GermanText.duration(minutes: m))") { edit(r) { $0.movedTimes = [today.description: TimeOfDay(minutes: ($0.time(on: today) ?? TimeOfDay(.now)).minutes + m)] } }
                    } }
                    Button("Eine Woche pausieren", systemImage: "pause") { edit(r) { $0.suspendedUntil = today.adding(6) } }
                    if r.suspendedUntil != nil || r.skippedDays.contains(today) { Button("Wieder aufnehmen", systemImage: "play") { edit(r) { $0.suspendedUntil = nil; $0.skippedDays.remove(today) } } }
                }
            }
            if !model.routineLogs.isEmpty { Section("Rückblick") { RoutineChart() } }
            Section("Vorschläge") {
                ForEach(Routine.suggestions.filter { s in !model.routines.contains { $0.name == s.name } }) { s in
                    Button { var r = s; r.id = UUID(); r.startDay = today; model.router.sheet = .routine(r) } label: { Label(s.name, systemImage: s.symbol) }
                }
            }
        }
        .scrollContentBackground(.hidden).contentMargins(.bottom, 80)
        .overlay(alignment: .bottomTrailing) { FloatingAddButton(label: "Routine hinzufügen") { var r = Routine(); r.startDay = today; model.router.sheet = .routine(r) } }
    }

    private func edit(_ r: Routine, _ change: (inout Routine) -> Void) {
        var copy = r
        change(&copy)
        model.save(copy)
    }
}

/// Neutraler Rückblick ohne Serien, Ziele oder Bewertung.
private struct RoutineChart: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        let start = model.today.adding(-13)
        let visible = Set(model.routines.filter(\.showsProgress).map(\.id))
        let logs = model.routineLogs.filter { $0.day >= start && visible.contains($0.routineID) }
        Chart(Day.range(start, model.today), id: \.self) { day in
            BarMark(x: .value("Tag", day.date(), unit: .day), y: .value("Routinen", logs.filter { $0.day == day }.count)).foregroundStyle(theme.accent.gradient).cornerRadius(4)
        }
        .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
        .chartXAxis { AxisMarks(values: .stride(by: .day, count: 3)) { AxisValueLabel(format: .dateTime.day().month(.defaultDigits)) } }
        .frame(height: 130)
        .accessibilityLabel("Abgeschlossene Routinen der letzten 14 Tage: \(logs.count)")
    }
}

struct RoutineEditor: View {
    @State var routine: Routine
    @Environment(AppModel.self) private var model
    @State private var newStep = ""

    var body: some View {
        EditorFrame(title: "Routine", canSave: !routine.name.trimmingCharacters(in: .whitespaces).isEmpty, onSave: save) {
            Section {
                TextField("Name", text: $routine.name).accessibilityIdentifier("title")
                SymbolField(symbol: $routine.symbol)
                ColorField(title: "Farbe", hex: $routine.colorHex)
            }
            Section("Schritte · \(GermanText.duration(minutes: routine.totalMinutes))") {
                ForEach($routine.steps) { $step in
                    HStack {
                        TextField("Schritt", text: $step.title)
                        Stepper(value: $step.minutes, in: 1...240) { Text(verbatim: "\(step.minutes) Min.").font(.footnote).foregroundStyle(.secondary) }.fixedSize()
                    }
                }
                .onDelete { routine.steps.remove(atOffsets: $0) }
                .onMove { routine.steps.move(fromOffsets: $0, toOffset: $1) }
                HStack {
                    TextField("Neuer Schritt", text: $newStep).onSubmit(addStep)
                    Button("Hinzufügen", systemImage: "plus.circle.fill", action: addStep).labelStyle(.iconOnly).disabled(newStep.isEmpty)
                }
            }
            Section("Zeitplan") {
                OptionalTimeField(title: "Feste Uhrzeit", time: $routine.time, fallback: TimeOfDay(7))
                RecurrenceEditor(rule: $routine.recurrence, start: routine.startDay)
                if routine.time != nil { Toggle("Erinnern", isOn: $routine.notifies) }
                Toggle("Im Urlaub pausieren", isOn: $routine.pausesOnVacation)
                Toggle("An Feiertagen pausieren", isOn: $routine.pausesOnHolidays)
                OptionalDayField(title: "Pausieren bis", day: $routine.suspendedUntil)
            }
            Section { Toggle("Im Rückblick zeigen", isOn: $routine.showsProgress) }
        }
    }

    private func addStep() {
        guard !newStep.isEmpty else { return }
        routine.steps.append(RoutineStep(title: newStep))
        newStep = ""
    }

    private func save() {
        addStep()
        if routine.time == nil { routine.notifies = false }
        model.save(routine)
        if routine.notifies { Task { await model.notifications.requestAuthorization(); model.scheduleSync() } }
    }
}

struct RoutineRunView: View {
    let routineID: UUID
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if let r = model.routines.first(where: { $0.id == routineID }), let run = r.run, let step = r.currentStep {
                    let color = Color(hex: r.colorHex)
                    VStack(spacing: 28) {
                        ProgressRing(value: r.progress, color: color, width: 14).frame(width: 210, height: 210).overlay {
                            VStack {
                                Image(systemName: r.symbol).font(.largeTitle).foregroundStyle(color)
                                if let paused = run.pausedAt { Text(verbatim: TimeText.clock(paused.timeIntervalSince(run.stepStartedAt))) } else { Text(run.stepStartedAt, style: .timer) }
                            }.monospacedDigit().font(.title3)
                        }
                        VStack(spacing: 6) {
                            Text(verbatim: step.title).font(.largeTitle.bold()).multilineTextAlignment(.center)
                            Text(verbatim: "Etwa \(step.minutes) Min.").foregroundStyle(.secondary)
                        }
                        HStack(spacing: 14) {
                            Button("Überspringen", systemImage: "forward.fill") { model.finishRoutineStep(routineID, skipping: true) }.buttonStyle(.glass)
                            Button(run.pausedAt == nil ? "Pause" : "Weiter", systemImage: run.pausedAt == nil ? "pause.fill" : "play.fill") { model.toggleRoutinePause(routineID) }.buttonStyle(.glass)
                        }
                        Button { model.finishRoutineStep(routineID) } label: { Label("Erledigt", systemImage: "checkmark").frame(maxWidth: .infinity) }.buttonStyle(.glassProminent).controlSize(.extraLarge).tint(color)
                    }.padding()
                } else {
                    ContentUnavailableView { Label("Geschafft", systemImage: "leaf.fill") } description: { Text("Nimm dir einen Moment.") } actions: { Button("Schließen") { dismiss() }.buttonStyle(.glassProminent) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).themedBackground().animation(theme.animation, value: model.routines)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "chevron.down") { dismiss() } }
                ToolbarItem(placement: .destructiveAction) { Button("Beenden") { model.cancelRoutine(routineID); dismiss() } }
            }
        }
    }
}
