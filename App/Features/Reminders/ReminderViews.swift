import SwiftUI
import TageshainCore

/// Tab „Listen“ mit Erinnerungen, Einkauf und Routinen.
struct ListsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        @Bindable var router = model.router
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Bereich", selection: $router.listSection) {
                    Text("Erinnerungen").tag(0)
                    Text("Einkauf").tag(1)
                    if !model.settings.simpleMode || router.listSection == 2 { Text("Routinen").tag(2) }
                }.pickerStyle(.segmented).padding(.horizontal).padding(.bottom, 8)
                Group {
                    switch router.listSection {
                    case 1: ShoppingListsView()
                    case 2: RoutineListView()
                    default: ReminderListView()
                    }
                }.arrival(.lists)
            }
            .animation(theme.animation, value: router.listSection)
            .themedBackground()
            .navigationTitle(["Erinnerungen", "Einkauf", "Routinen"][min(router.listSection, 2)]).navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct ReminderRow: View {
    let reminder: Reminder
    @Environment(AppModel.self) private var model

    var body: some View {
        let color = model.color(for: reminder)
        HStack(alignment: .top, spacing: 12) {
            Button { reminder.isCompleted ? model.reopen(reminder) : model.complete(reminder) } label: {
                Image(systemName: reminder.isCompleted ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(color).contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain).accessibilityLabel(reminder.isCompleted ? "\(reminder.title) wieder öffnen" : "\(reminder.title) erledigen")
            Button { model.router.sheet = .reminder(reminder) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        if reminder.priority == .high { Image(systemName: "exclamationmark").font(.footnote.bold()).foregroundStyle(.red).accessibilityLabel("Hohe Priorität") }
                        Text(verbatim: reminder.title).strikethrough(reminder.isCompleted).foregroundStyle(reminder.isCompleted ? .secondary : .primary)
                    }
                    if let line = detail { Text(verbatim: line).font(.footnote).foregroundStyle(reminder.isOverdue(now: .now) ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary)) }
                    if !reminder.subtasks.isEmpty { Label("\(reminder.subtasks.filter(\.isDone).count)/\(reminder.subtasks.count)", systemImage: "checklist").font(.caption).foregroundStyle(.secondary) }
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }.buttonStyle(.plain)
        }
    }

    private var detail: String? {
        var parts: [String] = []
        if let s = reminder.snoozedUntil, s > .now { parts.append("Schlummert bis \(TimeOfDay(s).text)") }
        if let day = reminder.dueDay { parts.append(GermanText.relative(day, today: model.today) + (reminder.dueTime.map { ", \($0.text)" } ?? "")) }
        if reminder.recurrence.repeats { parts.append(reminder.recurrence.summary(start: reminder.startDay ?? reminder.dueDay ?? model.today)) }
        parts += reminder.tags.map { "#\($0)" }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

struct ReminderListView: View {
    enum Filter: String, CaseIterable { case open = "Offen", done = "Erledigt", archive = "Archiv", trash = "Papierkorb" }
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var query = ""
    @State private var filter: Filter = .open
    @State private var category: UUID?
    @State private var selection: Set<UUID> = []
    @State private var isSelecting = false
    @State private var showsImport = false

    private var filtered: [Reminder] {
        let list = model.reminders.filter { r in
            switch filter {
            case .open: r.isActive
            case .done: r.isCompleted && r.trashedAt == nil && !r.isArchived
            case .archive: r.isArchived && r.trashedAt == nil
            case .trash: r.trashedAt != nil
            }
        }.filter { (category == nil || $0.categoryID == category) && ReminderGrouping.matches($0, query: query) }
        return ReminderGrouping.sorted(list, by: model.settings.reminderSort)
    }

    var body: some View {
        let list = filtered
        let now = Date.now
        List(selection: isSelecting ? $selection : nil) {
            if list.isEmpty {
                ContentUnavailableView(query.isEmpty ? "Nichts vorhanden" : "Nichts gefunden", systemImage: query.isEmpty ? "checkmark.circle" : "magnifyingglass",
                                       description: Text(filter == .open && query.isEmpty ? "Tippe auf Plus, um etwas festzuhalten." : "Hier ist gerade nichts."))
                    .listRowBackground(Color.clear)
            } else if filter == .open {
                ForEach(ReminderGrouping.Section.allCases, id: \.self) { section in
                    let items = list.filter { ReminderGrouping.section($0, now: now) == section }
                    if !items.isEmpty { Section(section.title) { ForEach(items) { row($0) } } }
                }
            } else {
                Section { ForEach(list) { row($0) } } footer: { if filter == .trash { Text("Gelöschte Erinnerungen werden nach 30 Tagen endgültig entfernt.") } }
            }
        }
        .environment(\.editMode, .constant(isSelecting ? .active : .inactive))
        .scrollContentBackground(.hidden).contentMargins(.bottom, 80)
        .searchable(text: $query, prompt: "Erinnerungen durchsuchen")
        .animation(theme.animation, value: list.map(\.id))
        .overlay(alignment: .bottomTrailing) { if !isSelecting { PlusButton() } }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { Button(isSelecting ? "Fertig" : "Auswählen") { isSelecting.toggle(); selection = [] } }
            ToolbarItem {
                Menu("Ansicht", systemImage: "line.3.horizontal.decrease") {
                    Picker("Zeigen", selection: $filter) { ForEach(Filter.allCases, id: \.self) { Text(verbatim: $0.rawValue).tag($0) } }
                    Picker("Sortieren", selection: model.binding(\.reminderSort)) { ForEach(ReminderGrouping.Sort.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }
                    Picker("Kategorie", selection: $category) {
                        Text("Alle Kategorien").tag(UUID?.none)
                        ForEach(model.categories) { Label($0.name, systemImage: $0.symbol).tag(UUID?.some($0.id)) }
                    }
                    Divider()
                    Button("Aus Apple Erinnerungen kopieren …", systemImage: "square.and.arrow.down") { showsImport = true }
                }
            }
            if isSelecting {
                ToolbarItemGroup(placement: .bottomBar) {
                    Button("Erledigen", systemImage: "checkmark") { apply { list in list.filter(\.isActive).forEach(model.complete) } }
                    Button("Auf morgen", systemImage: "sunrise") { apply(model.moveToTomorrow) }
                    Button("Archivieren", systemImage: "archivebox") { apply { model.save($0.map { var r = $0; r.isArchived = true; return r }) } }
                    Button("Löschen", systemImage: "trash", role: .destructive) { apply(model.trash) }
                }
            }
        }
        .sheet(isPresented: $showsImport) { ReminderImportView() }
    }

    private func apply(_ action: ([Reminder]) -> Void) {
        action(model.reminders.filter { selection.contains($0.id) })
        selection = []
        isSelecting = false
    }

    private func row(_ r: Reminder) -> some View {
        ReminderRow(reminder: r).tag(r.id)
            .swipeActions(edge: .leading) {
                if r.trashedAt != nil { Button("Wiederherstellen", systemImage: "arrow.uturn.backward") { var c = r; c.trashedAt = nil; model.save(c) }.tint(.green) } else if r.isActive {
                    Button("Morgen", systemImage: "sunrise") { model.moveToTomorrow([r]) }.tint(.orange)
                    Button("Schlummern", systemImage: "zzz") { model.snooze(r, minutes: model.settings.snoozeMinutes) }.tint(.indigo)
                }
            }
            .swipeActions(edge: .trailing) {
                Button("Löschen", systemImage: "trash", role: .destructive) { if r.trashedAt != nil { model.delete(r) } else { model.trash([r]) } }
                if r.trashedAt == nil { Button(r.isArchived ? "Zurückholen" : "Archivieren", systemImage: "archivebox") { var c = r; c.isArchived.toggle(); model.save(c) }.tint(.gray) }
            }
            .contextMenu {
                Button("Duplizieren", systemImage: "plus.square.on.square") { model.router.sheet = .reminder(r.duplicated()) }
                if r.isActive {
                    Menu("Schlummern", systemImage: "zzz") { ForEach([5, 15, 30, 60, 180], id: \.self) { m in Button(GermanText.duration(minutes: m)) { model.snooze(r, minutes: m) } } }
                    Button("Auf morgen verschieben", systemImage: "sunrise") { model.moveToTomorrow([r]) }
                }
            }
    }
}

struct ReminderEditor: View {
    @State var reminder: Reminder
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var newSubtask = ""
    @State private var tagText = ""
    @State private var showsAll = false
    private var isSimple: Bool { model.settings.simpleMode && !showsAll }

    private var exists: Bool { model.reminders.contains { $0.id == reminder.id } }

    var body: some View {
        EditorFrame(title: exists ? "Erinnerung bearbeiten" : "Neue Erinnerung", canSave: !reminder.title.trimmingCharacters(in: .whitespaces).isEmpty, onSave: save) {
            Section {
                TextField("Titel", text: $reminder.title).accessibilityIdentifier("title")
                if !isSimple { TextField("Beschreibung", text: $reminder.details, axis: .vertical) }
            }
            Section("Fälligkeit") {
                OptionalDayField(title: "Datum festlegen", day: $reminder.dueDay)
                if reminder.dueDay != nil {
                    OptionalTimeField(title: "Uhrzeit festlegen", time: $reminder.dueTime)
                    RecurrenceEditor(rule: $reminder.recurrence, start: reminder.startDay ?? reminder.dueDay ?? model.today)
                }
            }
            if reminder.dueDay != nil {
                Section {
                    Toggle("Benachrichtigen", isOn: $reminder.notifies)
                    if reminder.notifies {
                        if !isSimple {
                            LeadTimePicker(minutes: $reminder.leadMinutes)
                            Toggle("Zeitkritisch", isOn: $reminder.isTimeSensitive)
                        }
                    }
                } footer: { if reminder.isTimeSensitive { Text("Darf Fokusmodi durchbrechen, sofern du es in iOS erlaubst.") } }
            }
            if isSimple { MoreOptionsButton(showsAll: $showsAll) } else {
            Section("Unteraufgaben") {
                ForEach($reminder.subtasks) { $task in
                    HStack {
                        Button { task.isDone.toggle() } label: { Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle") }.buttonStyle(.borderless).accessibilityLabel(task.isDone ? "Erledigt" : "Offen")
                        TextField("Unteraufgabe", text: $task.title)
                    }
                }
                .onDelete { reminder.subtasks.remove(atOffsets: $0) }
                .onMove { reminder.subtasks.move(fromOffsets: $0, toOffset: $1) }
                HStack {
                    TextField("Neue Unteraufgabe", text: $newSubtask).onSubmit(addSubtask)
                    Button("Hinzufügen", systemImage: "plus.circle.fill", action: addSubtask).labelStyle(.iconOnly).disabled(newSubtask.isEmpty)
                }
            }
            Section("Details") {
                Picker("Priorität", selection: $reminder.priority) { ForEach(Priority.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }
                CategoryPicker(selection: $reminder.categoryID)
                TextField("Tags, mit Komma getrennt", text: $tagText).textInputAutocapitalization(.never)
                Picker("Ort", selection: $reminder.placeID) {
                    Text("Keiner").tag(UUID?.none)
                    ForEach(model.places) { Text(verbatim: $0.name).tag(UUID?.some($0.id)) }
                }
                Picker("Routine", selection: $reminder.routineID) {
                    Text("Keine").tag(UUID?.none)
                    ForEach(model.routines) { Text(verbatim: $0.name).tag(UUID?.some($0.id)) }
                }
                SymbolField(symbol: $reminder.symbol)
                OptionalColorField(hex: $reminder.colorHex, fallback: "#3E7D5A")
                TextField("Notizen", text: $reminder.notes, axis: .vertical).lineLimit(3...10)
            }
            }
            if exists {
                Section {
                    if let note = reminder.importNote { Label("Import: \(note)", systemImage: "info.circle").font(.footnote) }
                    LabeledContent("Erstellt") { Text(reminder.createdAt, format: .dateTime.day().month().year().hour().minute()) }
                    LabeledContent("Geändert") { Text(reminder.updatedAt, format: .dateTime.day().month().year().hour().minute()) }
                    if !reminder.completedDays.isEmpty { LabeledContent("Erledigt", value: "\(reminder.completedDays.count) ×") }
                    Button("In den Papierkorb", systemImage: "trash", role: .destructive) { model.trash([reminder]); dismiss() }
                }
            }
        }
        .onAppear { tagText = reminder.tags.joined(separator: ", ") }
    }

    private func addSubtask() {
        guard !newSubtask.isEmpty else { return }
        reminder.subtasks.append(Subtask(title: newSubtask))
        newSubtask = ""
    }

    private func save() {
        addSubtask()
        reminder.tags = tagText.split(separator: ",").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " #")) }.filter { !$0.isEmpty }
        if reminder.dueDay == nil {
            reminder.recurrence = RecurrenceRule()
            reminder.dueTime = nil
        }
        let old = model.reminders.first { $0.id == reminder.id }
        if old == nil { reminder.createdAt = .now }
        // Neues Datum oder neue Regel verankert die Serie neu.
        if old?.dueDay != reminder.dueDay || old?.recurrence != reminder.recurrence { reminder.startDay = reminder.recurrence.repeats ? reminder.dueDay : nil }
        reminder.snoozedUntil = nil
        reminder.updatedAt = .now
        model.save(reminder)
        syncLocationRule()
        if reminder.dueDay != nil, reminder.notifies { Task { await model.notifications.requestAuthorization(); model.scheduleSync() } }
    }

    /// Ein gewählter Ort erzeugt eine passende Ortsregel.
    private func syncLocationRule() {
        let existing = model.locationRules.first { $0.reminderID == reminder.id }
        guard let place = reminder.placeID else {
            if let existing { model.delete(existing) }
            return
        }
        var rule = existing ?? LocationRule()
        rule.placeID = place
        rule.reminderID = reminder.id
        rule.message = reminder.title
        if existing == nil {
            rule.repeats = false
            Task { await model.location.request(always: false) }
        }
        model.save(rule)
    }
}

struct ReminderImportView: View {
    @Environment(AppModel.self) private var model
    @State private var service = EventKitService()
    @State private var lists: [EventKitService.ReminderList] = []
    @State private var selection: Set<String> = []
    @State private var includeCompleted = false
    @State private var notifies = false
    @State private var isDenied = false
    @State private var isLoading = false

    private var known: Set<String> { Set(model.reminders.compactMap(\.externalID)) }

    var body: some View {
        let known = known
        EditorFrame(title: "Apple Erinnerungen", canSave: !selection.isEmpty, onSave: save) {
            Section {
                Toggle("Abgeschlossene einschließen", isOn: $includeCompleted)
                Toggle("Tageshain soll ebenfalls erinnern", isOn: $notifies)
                Button("Listen laden", systemImage: "arrow.down.circle") { load() }
            } footer: { Text("Es entstehen lokale Kopien. Deine Originale in Apple Erinnerungen bleiben unverändert und erinnern dich weiterhin. Je nach iOS-Einstellung synchronisiert Apple die Originale über iCloud – die Kopien in Tageshain nicht.") }
            if isLoading { ProgressView() }
            if isDenied { PermissionDeniedRow(text: "Ohne Zugriff auf Erinnerungen ist kein Import möglich.") }
            ForEach(lists) { list in
                let fresh = list.items.filter { !known.contains($0.id) }
                Section {
                    if fresh.isEmpty { Text(list.items.isEmpty ? "Leer" : "Alles bereits importiert").foregroundStyle(.secondary) }
                    ForEach(fresh) { c in
                        Button { selection.formSymmetricDifference([c.id]) } label: {
                            HStack {
                                Image(systemName: selection.contains(c.id) ? "checkmark.circle.fill" : "circle").foregroundStyle(.tint)
                                VStack(alignment: .leading) {
                                    Text(verbatim: c.reminder.title)
                                    if let note = c.reminder.importNote { Label(note, systemImage: "info.circle").font(.caption).foregroundStyle(.orange) }
                                }
                            }
                        }.buttonStyle(.plain).accessibilityAddTraits(selection.contains(c.id) ? .isSelected : [])
                    }
                } header: {
                    HStack {
                        Text(verbatim: list.title)
                        Spacer()
                        if !fresh.isEmpty { Button("Alle") { selection.formUnion(fresh.map(\.id)) }.font(.caption) }
                    }
                }
            }
        }
    }

    private func load() {
        Task {
            guard await service.requestReminders() else { isDenied = true; return }
            isDenied = false
            isLoading = true
            lists = await service.reminderLists(includeCompleted: includeCompleted)
            selection = []
            isLoading = false
        }
    }

    private func save() {
        let known = known
        var seen: Set<String> = []
        var places = model.places
        var reminders: [Reminder] = []
        var newPlaces: [Place] = []
        var rules: [LocationRule] = []
        for c in lists.flatMap(\.items) where selection.contains(c.id) && !known.contains(c.id) && seen.insert(c.id).inserted {
            var r = c.reminder
            r.notifies = notifies
            if let place = c.place {
                let match = places.first { abs($0.latitude - place.latitude) < 0.0005 && abs($0.longitude - place.longitude) < 0.0005 } ?? place
                if match.id == place.id { places.append(place); newPlaces.append(place) }
                r.placeID = match.id
                var rule = LocationRule()
                rule.placeID = match.id
                rule.reminderID = r.id
                rule.message = r.title
                rule.repeats = false
                rule.isEnabled = notifies
                rules.append(rule)
            }
            reminders.append(r)
        }
        model.save(newPlaces)
        model.save(reminders)
        model.save(rules)
        if notifies { Task { await model.notifications.requestAuthorization(); model.scheduleSync() } }
    }
}
