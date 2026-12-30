import SwiftUI
import TageshainCore

/// Tab „Wecker“ mit Wecker, Timer und Stoppuhr.
struct ClockView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        @Bindable var router = model.router
        NavigationStack {
            VStack(spacing: 0) {
                if !model.settings.simpleMode || router.alarmSection != 0 { Picker("Bereich", selection: $router.alarmSection) {
                    Text("Wecker").tag(0)
                    Text("Timer").tag(1)
                    Text("Stoppuhr").tag(2)
                }.pickerStyle(.segmented).padding(.horizontal).padding(.bottom, 8) }
                switch router.alarmSection {
                case 1: TimerListView()
                case 2: StopwatchView()
                default: AlarmListView().arrival(.alarms)
                }
            }
            .animation(theme.animation, value: router.alarmSection)
            .themedBackground()
            .navigationTitle(["Wecker", "Timer", "Stoppuhr"][min(router.alarmSection, 2)]).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if router.alarmSection == 0, !model.settings.simpleMode { ToolbarItem { NavigationLink { AlarmDiagnosticsView() } label: { Label("Wecker-Diagnose", systemImage: "stethoscope") } } }
            }
            .overlay(alignment: .bottomTrailing) { if router.alarmSection != 2 { PlusButton(direct: router.alarmSection == 1 ? .timer : .alarm) } }
        }
    }
}

struct AlarmPermissionBanner: View {
    @Environment(AppModel.self) private var model

    static func isNeeded(_ model: AppModel) -> Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-store") { return false } // Store-Bilder zeigen den Zustand mit Erlaubnis.
        #endif
        return model.alarmService.authorization != .authorized && model.alarms.contains(where: \.isEnabled)
    }

    var body: some View {
        if Self.isNeeded(model) {
            VStack(alignment: .leading, spacing: 10) {
                Label("Wecker brauchen deine Erlaubnis", systemImage: "exclamationmark.triangle.fill").font(.headline).foregroundStyle(.orange)
                Text("Ohne diese Erlaubnis kann iOS deine Wecker nicht auslösen.").font(.subheadline).foregroundStyle(.secondary)
                if model.alarmService.authorization == .denied { OpenSettingsButton() } else {
                    Button("Wecker erlauben") { Task { await model.alarmService.requestAuthorization(); await model.syncNow() } }.buttonStyle(.glassProminent)
                }
            }.card()
        }
    }
}

struct OpenSettingsButton: View {
    @Environment(\.openURL) private var openURL
    var body: some View {
        Button("iOS-Einstellungen öffnen") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }.buttonStyle(.glass)
    }
}

struct AlarmListView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    private var groups: [(String, [AlarmDefinition])] {
        Dictionary(grouping: model.alarms.sorted { ($0.time, $0.name) < ($1.time, $1.name) }, by: \.group).sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    var body: some View {
        if model.alarms.isEmpty {
            EmptyHint(title: "Kein Wecker", symbol: "alarm", text: "Stelle einen Wecker, der Feiertage, Urlaub und deine Schichten kennt.").frame(maxHeight: .infinity)
        } else {
            List {
                // Eigene Abschnitte, damit die Karten nicht zu einer verschmelzen.
                if AlarmPermissionBanner.isNeeded(model) {
                    Section { AlarmPermissionBanner().listRowBackground(Color.clear).listRowInsets(EdgeInsets()).listRowSeparator(.hidden) }
                }
                if let next = model.nextAlarm() {
                    Section { AlarmHero(date: next.date, title: "Nächstes Klingeln").arrival(.alarms, order: 1, from: 0.9).listRowInsets(EdgeInsets()) }
                }
                ForEach(groups, id: \.0) { name, alarms in
                    Section {
                        ForEach(alarms) { AlarmRow(alarm: $0) }
                    } header: {
                        if !name.isEmpty {
                            HStack {
                                Text(verbatim: name)
                                Spacer()
                                Button(alarms.contains(where: \.isEnabled) ? "Alle aus" : "Alle ein") {
                                    let on = !alarms.contains(where: \.isEnabled)
                                    alarms.forEach { set($0, enabled: on) }
                                }.font(.caption)
                            }
                        }
                    }
                }
                if model.settings.keepsAlarmHistory, !model.alarmHistory.isEmpty {
                    Section("Verlauf") {
                        ForEach(model.alarmHistory.prefix(20)) { h in LabeledContent(h.name) { Text(h.firedAt, format: .dateTime.day().month().hour().minute()) } }
                            .onDelete { offsets in model.delete(offsets.map { model.alarmHistory[$0] }) }
                    }
                }
            }
            .scrollContentBackground(.hidden).contentMargins(.bottom, 80)
            .animation(theme.animation, value: model.alarms)
        }
    }

    private func set(_ alarm: AlarmDefinition, enabled: Bool) { AlarmRow.toggle(alarm, on: enabled, model: model) }
}

struct AlarmRow: View {
    let alarm: AlarmDefinition
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    static func toggle(_ alarm: AlarmDefinition, on: Bool, model: AppModel) {
        var a = alarm
        a.isEnabled = on
        if on, a.schedule == .once, a.onceDay.map({ $0.date(at: a.time) <= .now }) ?? true { a.onceDay = AlarmPlanner.resolvedOnceDay(time: a.time, now: .now) }
        model.save(a)
        Haptics.play(.toggle)
        if on, let next = AlarmPlanner.nextFire(a, after: .now, calendar: model.workCalendar) { model.router.toast = .alarm(a, at: next.date) }
        if on { Task { await model.alarmService.requestAuthorization(); await model.syncNow() } }
    }

    var body: some View {
        let calendar = model.workCalendar
        let next = AlarmPlanner.nextFire(alarm, after: .now, calendar: calendar)
        HStack(spacing: 14) {
            SymbolBadge(symbol: alarm.symbol, color: Color(hex: alarm.colorHex))
                .symbolEffect(.bounce, value: alarm.isEnabled).saturation(alarm.isEnabled ? 1 : 0.1).opacity(alarm.isEnabled ? 1 : 0.6).animation(theme.animation, value: alarm.isEnabled)
            Button { model.router.sheet = .alarm(alarm) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: alarm.time.text).font(.system(.title, design: .rounded, weight: .medium)).monospacedDigit().contentTransition(.numericText()).foregroundStyle(alarm.isEnabled ? .primary : .secondary)
                    Text(verbatim: "\(alarm.name) · \(alarm.scheduleText)").font(.subheadline).foregroundStyle(.secondary)
                    if let note = note(next: next?.day, calendar: calendar) { Text(verbatim: note).font(.caption).foregroundStyle(.tint) }
                    if model.alarmService.failed.contains(alarm.id) { Label("Nicht vollständig geplant", systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange) }
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }.buttonStyle(.plain)
            Toggle(alarm.name, isOn: Binding(get: { alarm.isEnabled }, set: { Self.toggle(alarm, on: $0, model: model) })).labelsHidden()
        }
        .swipeActions(edge: .trailing) { Button("Löschen", systemImage: "trash", role: .destructive) { model.delete(alarm) } }
        .swipeActions(edge: .leading) {
            if let day = next?.day, alarm.schedule != .once { Button("Nächsten überspringen", systemImage: "forward.end") { skip(day) }.tint(.orange) }
        }
        .contextMenu {
            if let day = next?.day, alarm.schedule != .once { Button("\(GermanText.relative(day, today: model.today)) überspringen", systemImage: "forward.end") { skip(day) } }
            if alarm.skippedDays.contains(where: { $0 >= model.today }) {
                Button("Übersprungene wieder aktivieren", systemImage: "arrow.uturn.backward") { var a = alarm; a.skippedDays = []; model.save(a) }
            }
            Button("Duplizieren", systemImage: "plus.square.on.square") { model.router.sheet = .alarm(alarm.duplicated()) }
            Button("Löschen", systemImage: "trash", role: .destructive) { model.delete(alarm) }
        }
    }

    private func skip(_ day: Day) {
        var a = alarm
        a.skippedDays = a.skippedDays.filter { $0 >= model.today }.union([day])
        model.save(a)
    }

    /// Erklärt transparent, warum heute oder morgen nicht geklingelt wird.
    private func note(next: Day?, calendar: WorkCalendar) -> String? {
        guard alarm.isEnabled else { return nil }
        for offset in 0...1 {
            let day = model.today.adding(offset)
            if offset == 0, day.date(at: alarm.time) < .now { continue }
            if case .suppressed(let reason) = AlarmPlanner.decision(alarm, on: day, calendar: calendar) { return "\(offset == 0 ? "Heute" : "Morgen") deaktiviert – \(reason)" }
        }
        guard let next else { return "Kein kommender Termin" }
        return "Nächstes Klingeln: \(GermanText.relative(next, today: model.today))"
    }
}

struct AlarmEditor: View {
    @State var alarm: AlarmDefinition
    @State private var wheel: WheelTime
    @State private var showsAll = false
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    init(alarm: AlarmDefinition) {
        _alarm = State(initialValue: alarm)
        _wheel = State(initialValue: WheelTime(alarm.time))
    }

    private var isSimple: Bool { model.settings.simpleMode && !showsAll }
    /// Im einfachen Modus nur die gebräuchlichen Zeitpläne, dazu der bereits gewählte.
    private var schedules: [AlarmDefinition.Schedule] {
        AlarmDefinition.Schedule.allCases.filter { !isSimple || [.once, .daily, .weekdays, .workweek, .weekend, alarm.schedule].contains($0) }
    }
    private var exists: Bool { model.alarms.contains { $0.id == alarm.id } }
    private var isValid: Bool {
        switch alarm.schedule {
        case .weekdays: !alarm.weekdays.isEmpty
        case .abWeeks: !alarm.weekdays.isEmpty || !alarm.weekBWeekdays.isEmpty
        case .shifts: !alarm.shiftTimes.isEmpty
        case .dates: !alarm.dateTimes.isEmpty
        default: true
        }
    }

    var body: some View {
        EditorFrame(title: exists ? "Wecker bearbeiten" : "Neuer Wecker", canSave: isValid, onSave: save) {
            Section {
                LiveAlarmHero(alarm: alarm, wheel: wheel, title: exists ? "Klingelt" : "Neuer Wecker")
                    .listRowInsets(EdgeInsets()).listRowSeparator(.hidden)
                TimeWheel(wheel: wheel) { alarm.time = $0 }.listRowSeparator(.hidden)
                TextField("Name", text: $alarm.name).accessibilityIdentifier("title")
            }
            Section("Zeitplan") {
                Picker("Art", selection: $alarm.schedule) { ForEach(schedules, id: \.self) { Text(verbatim: $0.title).tag($0) } }
                scheduleFields
                if !isSimple, alarm.schedule != .once {
                    OptionalDayField(title: "Startet später", day: $alarm.startDay)
                    OptionalDayField(title: "Endet", day: $alarm.endDay)
                }
                if !isSimple, alarm.schedule == .once || alarm.schedule == .dates || alarm.endDay != nil {
                    Toggle("Temporär: nach dem Klingeln entfernen", isOn: $alarm.isTemporary)
                }
            }
            if isSimple { MoreOptionsButton(showsAll: $showsAll) } else {
            if alarm.schedule != .once {
                Section {
                    Toggle("An Feiertagen nicht klingeln", isOn: $alarm.skipsHolidays)
                    if alarm.skipsHolidays { NavigationLink("Ausnahmen: trotzdem klingeln") { HolidayExceptionPicker(selection: $alarm.ringOnHolidays) } }
                    Toggle("Im Urlaub pausieren", isOn: $alarm.pausesOnVacation)
                    Toggle("In persönlicher Auszeit pausieren", isOn: $alarm.pausesOnTimeOff)
                    if alarm.schedule != .workdays { Toggle("Nur an Arbeitstagen", isOn: $alarm.onlyWorkdays) }
                } header: { Text("Intelligente Ausnahmen") } footer: { Text(verbatim: "Feiertage gelten für \(model.settings.work.state.name). Danach klingelt der Wecker automatisch wieder.") }
                Section { NavigationLink("Kommende 30 Tage ansehen") { AlarmPreview(alarm: resolved) } }
            }
            Section {
                Toggle("Schlummern", isOn: $alarm.allowsSnooze).disabled(alarm.wakeTask.isActive)
                if alarm.allowsSnooze && !alarm.wakeTask.isActive { Stepper("\(alarm.snoozeMinutes) Minuten", value: $alarm.snoozeMinutes, in: 1...30) }
                Picker("Ton", selection: $alarm.sound) {
                    Text("Systemton").tag("")
                    Text("Morgenlicht").tag("Morgenlicht.caf")
                    Text("Waldglocke").tag("Waldglocke.caf")
                }
            } header: { Text("Ton und Schlummern") } footer: { if alarm.wakeTask.isActive { Text("Mit Aufwachaufgabe ersetzt der Aufgaben-Knopf das Schlummern.") } }
            Section {
                Picker("Aufgabe", selection: $alarm.wakeTask.kind) { ForEach(WakeTask.Kind.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }
                if alarm.wakeTask.isActive {
                    Picker("Schwierigkeit", selection: $alarm.wakeTask.difficulty) { ForEach(WakeTask.Difficulty.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }
                    Stepper("Folgealarme: \(alarm.wakeTask.followUps)", value: $alarm.wakeTask.followUps, in: 0...WakeTask.maxFollowUps)
                    if alarm.wakeTask.followUps > 0 { Stepper("Abstand: \(alarm.wakeTask.followUpMinutes) Min.", value: $alarm.wakeTask.followUpMinutes, in: 1...15) }
                }
            } header: { Text("Zum Wachwerden") } footer: {
                Text("Du kannst den Wecker jederzeit über „Stopp“ beenden. Solange du die Aufgabe nicht gelöst hast, klingeln nur die hier eingestellten Folgealarme. In der App lassen sie sich immer sofort abschalten.")
            }
            Section("Darstellung") {
                SymbolField(symbol: $alarm.symbol)
                ColorField(title: "Farbe", hex: $alarm.colorHex)
                TextField("Gruppe (optional)", text: $alarm.group)
            }
            }
            if exists { Section { Button("Wecker löschen", systemImage: "trash", role: .destructive) { model.delete(alarm); dismiss() } } }
        }
    }

    @ViewBuilder
    private var scheduleFields: some View {
        switch alarm.schedule {
        case .once:
            Picker("Tag", selection: $alarm.onceDay.isPresent(default: model.today.adding(1))) {
                Text("Nächstes Erreichen der Uhrzeit").tag(false)
                Text("Bestimmtes Datum").tag(true)
            }
            if alarm.onceDay != nil { DayField(title: "Datum", day: $alarm.onceDay.unwrapped(or: model.today)) }
        case .weekdays:
            WeekdayPicker(selection: $alarm.weekdays)
            weekdayTimes(alarm.weekdays)
        case .daily: weekdayTimes(Set(1...7))
        case .workweek: weekdayTimes(Set(1...5))
        case .weekend: weekdayTimes([6, 7])
        case .interval:
            Stepper("Alle \(alarm.intervalDays) Tage", value: $alarm.intervalDays, in: 1...60)
            DayField(title: "Ab", day: $alarm.anchorDay)
        case .abWeeks:
            DayField(title: "Ein Tag in Woche A", day: $alarm.anchorDay)
            LabeledContent("Woche A", value: alarm.time.text)
            WeekdayPicker(selection: $alarm.weekdays)
            TimeField(title: "Woche B", time: $alarm.weekBTime)
            WeekdayPicker(selection: $alarm.weekBWeekdays)
        case .shifts:
            let plan = model.settings.work.shiftPlan
            if !plan.isEnabled || plan.shifts.isEmpty { Text("Lege zuerst unter Mehr → Arbeitstage & Schichten einen Schichtplan an.").font(.footnote).foregroundStyle(.secondary) }
            ForEach(plan.shifts) { shift in
                let time = Binding<TimeOfDay?>(get: { alarm.shiftTimes[shift.id.uuidString] }, set: { alarm.shiftTimes[shift.id.uuidString] = $0 })
                Toggle(isOn: time.isPresent(default: alarm.time)) { Label(shift.name, systemImage: shift.symbol) }
                if time.wrappedValue != nil { TimeField(title: "Uhrzeit", time: time.unwrapped(or: alarm.time)) }
            }
        case .dates: NavigationLink { AlarmDatesEditor(alarm: $alarm) } label: { LabeledContent("Tage", value: "\(alarm.dateTimes.count)") }
        case .workdays: Text(verbatim: "Deine Arbeitstage: \(GermanText.weekdayList(model.settings.work.workWeekdays))").font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func weekdayTimes(_ days: Set<Int>) -> some View {
        DisclosureGroup("Abweichende Uhrzeiten") {
            ForEach(days.sorted(), id: \.self) { day in
                let time = Binding<TimeOfDay?>(get: { alarm.weekdayTimes["\(day)"] }, set: { alarm.weekdayTimes["\(day)"] = $0 })
                Toggle(isOn: time.isPresent(default: alarm.time)) { Text(verbatim: GermanText.weekday(day)) }
                if time.wrappedValue != nil { TimeField(title: "Uhrzeit", time: time.unwrapped(or: alarm.time)) }
            }
        }
    }

    private var resolved: AlarmDefinition { Self.resolved(alarm) }

    static func resolved(_ alarm: AlarmDefinition) -> AlarmDefinition {
        var a = alarm
        a.isEnabled = true
        if a.name.trimmingCharacters(in: .whitespaces).isEmpty { a.name = "Wecker" }
        if a.schedule == .once, a.onceDay.map({ $0.date(at: a.time) <= .now }) ?? true { a.onceDay = AlarmPlanner.resolvedOnceDay(time: a.time, now: .now) }
        a.confirmedDays = []
        return a
    }

    private func save() {
        // Gilt auch, wenn das Rad beim Sichern noch ausläuft.
        alarm.time = wheel.time
        let saved = resolved
        model.save(saved)
        if let next = AlarmPlanner.nextFire(saved, after: .now, calendar: model.workCalendar) { model.router.toast = .alarm(saved, at: next.date) }
        Task { await model.alarmService.requestAuthorization(); await model.syncNow() }
    }
}

extension Toast {
    static func alarm(_ alarm: AlarmDefinition, at date: Date) -> Toast {
        Toast(symbol: "alarm.fill", title: alarm.name, text: "Klingelt \(AlarmHero.remaining(until: date))", colorHex: alarm.colorHex)
    }
}

/// Kopfbereich im Wecker-Editor. Er allein folgt dem Rad, damit das Formular beim Drehen ruhig bleibt.
private struct LiveAlarmHero: View {
    let alarm: AlarmDefinition
    let wheel: WheelTime
    let title: LocalizedStringKey
    @Environment(AppModel.self) private var model

    var body: some View {
        var a = alarm
        a.time = wheel.time
        return AlarmHero(date: AlarmPlanner.nextFire(AlarmEditor.resolved(a), after: .now, calendar: model.workCalendar)?.date, title: title, time: wheel.time, live: wheel.hours)
    }
}

/// Landschaft zur Weckzeit. Beim Drehen der Uhrzeit ziehen Sonne, Mond und Himmel mit.
struct AlarmHero: View {
    let date: Date?
    let title: LocalizedStringKey
    var time: TimeOfDay?
    /// Stellung des Rads in Stunden; damit folgt der Himmel direkt dem Finger.
    var live: Double?
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var arrived = false

    static func remaining(until date: Date) -> String {
        let minutes = max(1, Int((date.timeIntervalSinceNow / 60).rounded(.up)))
        if minutes >= 2880 { return "in \(minutes / 1440) Tagen" }
        return "in \(GermanText.duration(minutes: minutes))"
    }

    var body: some View {
        let shown = time ?? date.map { TimeOfDay($0) } ?? TimeOfDay(7)
        let hour = Double(shown.minutes) / 60
        TimelineView(.everyMinute) { _ in
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).opacity(0.9)
                Text(verbatim: shown.text).font(.system(size: 56, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText(value: hour))
                Text(verbatim: date.map { "\(GermanText.relative(Day($0), today: model.today)), \(Self.remaining(until: $0))" } ?? "Kein kommender Termin").font(.subheadline.weight(.medium)).contentTransition(.numericText())
                Spacer(minLength: 0)
            }
        }
        .animation(theme.animatesDecoration ? .smooth(duration: live == nil ? 0.6 : 0.25) : nil, value: shown)
        .foregroundStyle(Sky.text(hour)).shadow(color: .black.opacity(Sky.isDark(hour) ? 0.3 : 0), radius: 4)
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).frame(height: 188)
        .background { Landscape(hour: (live ?? hour) - (arrived || !theme.animatesDecoration ? 0 : 4), accent: theme.accent(at: live ?? hour), hills: 0.24, travels: true)
                .animation(theme.animatesDecoration && live == nil ? .smooth(duration: 0.6) : nil, value: shown) }
        .clipped()
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .combine)
        .onAppear { withAnimation(theme.animatesDecoration ? .smooth(duration: 1.4) : nil) { arrived = true } }
    }
}

struct AlarmDatesEditor: View {
    @Binding var alarm: AlarmDefinition
    @State private var day = Day(.now).adding(1)
    @State private var time = TimeOfDay(7)

    var body: some View {
        Form {
            Section("Tag hinzufügen") {
                DayField(title: "Datum", day: $day)
                TimeField(title: "Uhrzeit", time: $time)
                Button("Hinzufügen", systemImage: "plus") { alarm.dateTimes[day.description] = time; day = day.adding(1) }
            }
            Section("Geplante Tage") {
                let keys = alarm.dateTimes.keys.sorted()
                ForEach(keys, id: \.self) { key in LabeledContent(Day(key).map(GermanText.long) ?? key, value: alarm.dateTimes[key]?.text ?? "") }
                    .onDelete { offsets in offsets.map { keys[$0] }.forEach { alarm.dateTimes[$0] = nil } }
            }
        }.themedForm().navigationTitle("Monatsplan").onAppear { time = alarm.time }
    }
}

struct HolidayExceptionPicker: View {
    @Binding var selection: Set<HolidayKind>
    @Environment(AppModel.self) private var model
    var body: some View {
        let work = model.settings.work
        Form {
            Section { ForEach(HolidayCalculator.holidays(year: model.today.year, state: work.state, regional: work.regional)) { h in
                Toggle(h.name, isOn: Binding(get: { selection.contains(h.kind) }, set: { if $0 { selection.insert(h.kind) } else { selection.remove(h.kind) } }))
            } } footer: { Text("An den eingeschalteten Feiertagen klingelt der Wecker trotzdem.") }
        }.themedForm().navigationTitle("Trotzdem klingeln")
    }
}

struct AlarmPreview: View {
    let alarm: AlarmDefinition
    @Environment(AppModel.self) private var model
    var body: some View {
        let calendar = model.workCalendar
        List(0..<30, id: \.self) { offset in
            let day = model.today.adding(offset)
            HStack {
                Image(systemName: icon(day, calendar)).foregroundStyle(icon(day, calendar) == "bell.fill" ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                VStack(alignment: .leading) {
                    Text(verbatim: GermanText.long(day))
                    Text(verbatim: AlarmPlanner.explanation(alarm, on: day, calendar: calendar)).font(.footnote).foregroundStyle(.secondary)
                }
            }.accessibilityElement(children: .combine)
        }.themedForm().navigationTitle("Vorschau")
    }

    private func icon(_ day: Day, _ calendar: WorkCalendar) -> String {
        switch AlarmPlanner.decision(alarm, on: day, calendar: calendar) {
        case .rings: "bell.fill"
        case .suppressed: "bell.slash"
        case .notScheduled: "minus"
        }
    }
}

struct AlarmDiagnosticsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let service = model.alarmService
        List {
            Section("Status") {
                LabeledContent("Erlaubnis", value: service.authorization == .authorized ? "Erteilt" : service.authorization == .denied ? "Verweigert" : "Noch nicht gefragt")
                LabeledContent("Von iOS bestätigte Alarme", value: "\(service.systemAlarmCount)")
                LabeledContent("Von Tageshain vorgesehen", value: "\(service.plan.alarms.count)")
                LabeledContent("Letzter Abgleich") { if let date = service.lastSync { Text(date, style: .time) } else { Text("–") } }
                if let error = service.lastError { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange) } else if service.authorization == .authorized {
                    Label("Wecker sind konsistent geplant", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                }
                Button("Jetzt abgleichen", systemImage: "arrow.triangle.2.circlepath") { Task { await model.syncNow() } }
                if service.authorization == .denied { OpenSettingsButton() }
            }
            Section {
                ForEach(model.alarms.filter(\.isEnabled)) { a in
                    VStack(alignment: .leading) {
                        Text(verbatim: "\(a.time.text) \(a.name)")
                        Text(verbatim: horizon(a)).font(.footnote).foregroundStyle(service.truncated(a.id) ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                    }
                }
            } header: { Text("Vorausplanung") } footer: {
                Text("Einfache Wochenwecker übernimmt iOS dauerhaft. Wecker mit Ausnahmen, Schichten oder Aufgaben plant Tageshain als einzelne Termine voraus. Öffne die App gelegentlich, damit die Planung weiterläuft, und nach Reisen in eine andere Zeitzone.")
            }
            Section("Nächste Systemalarme") {
                ForEach(service.plan.alarms.prefix(20)) { p in
                    LabeledContent {
                        Text(p.nextFire, format: .dateTime.weekday().day().month().hour().minute())
                    } label: { Text(verbatim: (model.alarms.first { $0.id == p.alarmID }?.name ?? "Wecker") + (p.followUp > 0 ? " (Folgealarm \(p.followUp))" : "")) }.font(.subheadline)
                }
            }
            Section { Text("Wecker aus der Apple-Uhr-App kann Tageshain nicht lesen oder ändern, da Apple dafür keine Schnittstelle anbietet.").font(.footnote).foregroundStyle(.secondary) }
        }.themedForm().navigationTitle("Wecker-Diagnose").refreshable { await model.syncNow() }
    }

    private func horizon(_ a: AlarmDefinition) -> String {
        guard AlarmPlanner.nextFire(a, after: .now, calendar: model.workCalendar) != nil else { return "Kein kommender Termin" }
        guard let until = model.alarmService.plan.plannedUntil[a.id] else { return "Dauerhaft von iOS geplant" }
        return a.schedule == .once ? "Einzeltermin geplant" : "Geplant bis \(GermanText.dayMonth(until)) \(until.year)"
    }
}

extension AlarmService {
    func truncated(_ id: UUID) -> Bool { plan.truncated.contains(id) }
}
