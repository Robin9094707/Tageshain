import SwiftUI
import TageshainCore

struct EventEditor: View {
    @State var event: PlannerEvent
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmsDelete = false
    @State private var showsAll = false
    private var isSimple: Bool { model.settings.simpleMode && !showsAll }
    static let waste = [("Restmüll", "#5A6B7B"), ("Biomüll", "#8A6A4F"), ("Papier", "#3B6FB5"), ("Gelbe Tonne", "#E8A33D"), ("Sperrmüll", "#C4506A")]

    private var exists: Bool { model.events.contains { $0.id == event.id } }

    var body: some View {
        EditorFrame(title: exists ? "Termin bearbeiten" : "Neuer Termin", canSave: !event.title.trimmingCharacters(in: .whitespaces).isEmpty, onSave: save) {
            Section {
                TextField("Titel", text: $event.title).accessibilityIdentifier("title")
                if event.style == .household {
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(Self.waste, id: \.0) { name, color in
                                Button(name) { event.title = name; event.colorHex = color }.buttonStyle(.bordered).tint(Color(hex: color))
                            }
                        }
                    }.scrollIndicators(.hidden)
                }
                if !isSimple { Picker("Art", selection: $event.style) { ForEach(PlannerEvent.Style.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } } }
            }
            Section("Zeit") {
                Toggle("Ganztägig", isOn: $event.isAllDay)
                DayField(title: event.isAllDay ? "Von" : "Datum", day: $event.day)
                if event.isAllDay {
                    if !event.recurrence.repeats {
                        DatePicker("Bis", selection: Binding(get: { max(event.endDay ?? event.day, event.day).date() }, set: { let d = Day($0); event.endDay = d > event.day ? d : nil }), in: event.day.date()..., displayedComponents: .date)
                    }
                } else {
                    TimeField(title: "Beginn", time: $event.start)
                    DurationStepper(title: "Dauer", minutes: $event.durationMinutes)
                }
            }
            Section("Wiederholung") { RecurrenceEditor(rule: $event.recurrence, start: event.day) }
            Section("Erinnerung") {
                LeadTimePicker(minutes: $event.leadMinutes, atStart: "Zu Beginn")
                if !isSimple { Toggle("Am Vorabend erinnern", isOn: $event.eveningBefore) }
                if !isSimple, event.eveningBefore { TimeField(title: "Uhrzeit am Vorabend", time: $event.eveningTime) }
            }
            if isSimple { MoreOptionsButton(showsAll: $showsAll) } else {
            Section("Verknüpfungen") {
                Picker("Routine", selection: $event.routineID) {
                    Text("Keine").tag(UUID?.none)
                    ForEach(model.routines) { Text(verbatim: $0.name).tag(UUID?.some($0.id)) }
                }
                Picker("Aufgabe", selection: $event.reminderID) {
                    Text("Keine").tag(UUID?.none)
                    ForEach(model.openReminders.prefix(100)) { Text(verbatim: $0.title).tag(UUID?.some($0.id)) }
                }
                Picker("Wecker", selection: $event.alarmID) {
                    Text("Keiner").tag(UUID?.none)
                    ForEach(model.alarms) { Text(verbatim: "\($0.time.text) \($0.name)").tag(UUID?.some($0.id)) }
                }
                if let id = event.routineID, exists {
                    Button("Routine jetzt starten", systemImage: "play.fill") {
                        dismiss()
                        model.startRoutine(id)
                        Task { try? await Task.sleep(for: .milliseconds(500)); model.router.sheet = .runRoutine(id) }
                    }
                }
            }
            Section("Details") {
                CategoryPicker(selection: $event.categoryID)
                SymbolField(symbol: $event.symbol)
                OptionalColorField(hex: $event.colorHex, fallback: "#3B6FB5")
                TextField("Ort", text: $event.location)
                TextField("Notizen", text: $event.notes, axis: .vertical).lineLimit(3...8)
            }
            }
            if exists {
                Section { Button("Löschen", systemImage: "trash", role: .destructive) { confirmsDelete = true } }
                    .confirmationDialog("Diesen Eintrag löschen?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                        Button("Löschen", role: .destructive) { model.delete(event); dismiss() }
                    }
            }
        }
    }

    private func save() {
        if !event.isAllDay || event.recurrence.repeats { event.endDay = nil }
        model.save(event)
        if !event.leadMinutes.isEmpty || event.eveningBefore { Task { await model.notifications.requestAuthorization(); model.scheduleSync() } }
    }
}

struct TemplatesView: View {
    let day: Day
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var isWeek = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name der Vorlage", text: $name)
                    Toggle("Ganze Woche", isOn: $isWeek)
                    Button("Aus aktueller Planung speichern", systemImage: "square.and.arrow.down") {
                        let start = isWeek ? day.startOfWeek : day
                        model.save(DayTemplate.make(name: name, isWeek: isWeek, from: start, events: model.events, calendar: model.workCalendar))
                        name = ""
                    }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                } header: { Text("Neue Vorlage") } footer: { Text(verbatim: "Übernimmt \(isWeek ? "die Woche ab \(GermanText.dayMonth(day.startOfWeek))" : GermanText.long(day)).") }
                Section("Vorlage anwenden") {
                    if model.dayTemplates.isEmpty { Text("Noch keine Vorlagen").foregroundStyle(.secondary) }
                    ForEach(model.dayTemplates) { t in
                        Button {
                            model.save(t.instantiate(from: t.isWeek ? day.startOfWeek : day))
                            dismiss()
                        } label: {
                            LabeledContent { Text(verbatim: "\(t.entries.count) Einträge") } label: { Label(t.name, systemImage: t.isWeek ? "calendar" : "sun.max") }
                        }
                    }
                    .onDelete { offsets in model.delete(offsets.map { model.dayTemplates[$0] }) }
                }
            }
            .themedForm().navigationTitle("Vorlagen").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig", systemImage: "checkmark") { dismiss() } } }
        }
    }
}

struct ICSPreview: View {
    let result: ICSCalendar.ImportResult
    @Environment(AppModel.self) private var model
    @State private var asHousehold = false

    private var new: [PlannerEvent] {
        let known = Set(model.events.compactMap(\.externalID))
        return result.events.filter { $0.externalID.map { !known.contains($0) } ?? true }
    }

    var body: some View {
        let events = new
        EditorFrame(title: "ICS-Import", canSave: !events.isEmpty, onSave: {
            model.save(events.map { e in
                var copy = e
                if asHousehold {
                    copy.style = .household
                    copy.symbol = "trash.fill"
                    copy.categoryID = ItemCategory.householdID
                    copy.eveningBefore = true
                }
                return copy
            })
            if asHousehold { Task { await model.notifications.requestAuthorization(); model.scheduleSync() } }
        }) {
            Section {
                LabeledContent("Neue Termine", value: "\(events.count)")
                if result.events.count > events.count { LabeledContent("Bereits vorhanden", value: "\(result.events.count - events.count)") }
                if result.skipped > 0 { LabeledContent("Nicht lesbar", value: "\(result.skipped)") }
                Toggle("Als Abholtermine mit Erinnerung am Vorabend", isOn: $asHousehold)
            }
            if !result.simplified.isEmpty {
                Section("Wiederholung nicht vollständig übertragbar") { ForEach(result.simplified, id: \.self) { Text(verbatim: $0) } }
            }
            Section("Vorschau") { ForEach(events.prefix(100)) { e in LabeledContent(e.title, value: GermanText.dayMonth(e.day)) } }
        }
    }
}

struct CalendarImportView: View {
    @Environment(AppModel.self) private var model
    @State private var service = EventKitService()
    @State private var from = Day(.now)
    @State private var to = Day(.now).adding(30)
    @State private var candidates: [EventKitService.EventCandidate] = []
    @State private var selection: Set<String> = []
    @State private var isDenied = false
    /// Als Urlaub statt als Termin übernehmen.
    var asVacation = false

    var body: some View {
        EditorFrame(title: "Apple Kalender", canSave: !selection.isEmpty, onSave: save) {
            Section {
                DayField(title: "Von", day: $from)
                DayField(title: "Bis", day: $to)
                Button("Termine anzeigen", systemImage: "magnifyingglass") { load() }
            } footer: { Text("Tageshain legt nur lokale Kopien der ausgewählten Termine an. Dein Apple Kalender wird nicht verändert.") }
            if isDenied { PermissionDeniedRow(text: "Ohne Kalenderzugriff kann Tageshain keine Termine anzeigen.") }
            if !candidates.isEmpty {
                Section {
                    Button(selection.count == candidates.count ? "Auswahl aufheben" : "Alle auswählen") { selection = selection.count == candidates.count ? [] : Set(candidates.map(\.id)) }
                    ForEach(candidates) { c in
                        Button { selection.formSymmetricDifference([c.id]) } label: {
                            HStack {
                                Image(systemName: selection.contains(c.id) ? "checkmark.circle.fill" : "circle").foregroundStyle(.tint)
                                VStack(alignment: .leading) {
                                    Text(verbatim: c.title)
                                    Text(verbatim: "\(GermanText.dayMonth(c.event.day)) · \(c.event.timeText) · \(c.calendar)").font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                        }.buttonStyle(.plain).accessibilityAddTraits(selection.contains(c.id) ? .isSelected : [])
                    }
                } footer: { Text("Terminserien werden als einzelne Termine kopiert.") }
            }
        }
    }

    private func load() {
        Task {
            guard await service.requestCalendar() else { isDenied = true; return }
            isDenied = false
            let known = Set(model.events.compactMap(\.externalID) + model.vacations.compactMap(\.externalID))
            candidates = service.events(from: from, to: max(from, to)).filter { !known.contains($0.id) && (!asVacation || $0.event.isAllDay) }
            selection = []
        }
    }

    private func save() {
        let chosen = candidates.filter { selection.contains($0.id) }.map(\.event)
        if asVacation {
            model.save(chosen.map { e in
                var v = Vacation(title: e.title, start: e.day, end: e.endDay ?? e.day)
                v.location = e.location
                v.externalID = e.externalID
                return v
            })
        } else { model.save(chosen) }
    }
}

struct PermissionDeniedRow: View {
    let text: LocalizedStringKey
    @Environment(\.openURL) private var openURL
    var body: some View {
        Section {
            Label(text, systemImage: "hand.raised").foregroundStyle(.secondary)
            Button("iOS-Einstellungen öffnen") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
        }
    }
}
