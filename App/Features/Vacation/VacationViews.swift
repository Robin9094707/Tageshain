import SwiftUI
import TageshainCore

enum VacationText {
    static func countdown(_ v: Vacation, today: Day) -> String {
        switch v.phase(today: today) {
        case .upcoming(let d): d == 1 ? "Beginnt morgen" : "Noch \(d) Tage"
        case .running(let day, let count): day == count ? "Letzter Tag" : "Tag \(day) von \(count) · noch \(count - day) Tage"
        case .past: "Vergangen"
        }
    }
}

struct VacationListView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: Vacation?
    @State private var showsImport = false

    var body: some View {
        let today = model.today
        let current = model.vacations.filter { $0.endDay >= today }.sorted { $0.startDay < $1.startDay }
        let past = model.vacations.filter { $0.endDay < today }.sorted { $0.startDay > $1.startDay }
        List {
            Section("Aktuell und geplant") {
                if current.isEmpty { Text("Kein Urlaub eingetragen").foregroundStyle(.secondary) }
                ForEach(current) { row($0, today) }.onDelete { o in model.delete(o.map { current[$0] }) }
            }
            if !past.isEmpty { Section("Vergangen") { ForEach(past) { row($0, today) }.onDelete { o in model.delete(o.map { past[$0] }) } } }
            Section { Button("Aus Apple Kalender kopieren …", systemImage: "calendar.badge.checkmark") { showsImport = true } } footer: { Text("Ob Wecker und Routinen im Urlaub pausieren, stellst du dort jeweils einzeln ein.") }
        }
        .themedForm().navigationTitle("Urlaub & Auszeiten")
        .toolbar { ToolbarItem { Button("Urlaub hinzufügen", systemImage: "plus") { editing = Vacation(title: "Urlaub", start: today, end: today.adding(6)) } } }
        .sheet(item: $editing) { VacationEditor(vacation: $0) }
        .sheet(isPresented: $showsImport) { CalendarImportView(asVacation: true) }
    }

    private func row(_ v: Vacation, _ today: Day) -> some View {
        Button { editing = v } label: {
            VStack(alignment: .leading, spacing: 2) {
                Label(v.title, systemImage: v.type == .vacation ? "beach.umbrella" : "leaf").font(.headline)
                Text(verbatim: v.dayCount == 1 ? GermanText.long(v.startDay) : "\(GermanText.dayMonth(v.startDay)) – \(GermanText.dayMonth(v.endDay)) \(v.endDay.year) · \(v.dayCount) Tage").font(.subheadline).foregroundStyle(.secondary)
                Text(verbatim: VacationText.countdown(v, today: today)).font(.caption).foregroundStyle(.tint)
            }
        }.buttonStyle(.plain)
    }
}

struct VacationEditor: View {
    @State var vacation: Vacation
    @Environment(AppModel.self) private var model
    var body: some View {
        EditorFrame(title: "Urlaub", canSave: !vacation.title.isEmpty, onSave: { vacation.endDay = max(vacation.startDay, vacation.endDay); model.save(vacation) }) {
            TextField("Titel", text: $vacation.title)
            Picker("Art", selection: $vacation.type) { ForEach(Vacation.Kind.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }
            DayField(title: "Erster Tag", day: $vacation.startDay)
            DatePicker("Letzter Tag", selection: Binding(get: { max(vacation.startDay, vacation.endDay).date() }, set: { vacation.endDay = Day($0) }), in: vacation.startDay.date()..., displayedComponents: .date)
            TextField("Ort (optional)", text: $vacation.location)
            TextField("Notizen", text: $vacation.notes, axis: .vertical).lineLimit(3...8)
        }
    }
}

struct WorkCalendarView: View {
    @Environment(AppModel.self) private var model
    @State private var year = Day(.now).year

    var body: some View {
        let work = model.settings.work
        Form {
            Section {
                Picker("Bundesland", selection: model.binding(\.work.state)) { ForEach(FederalState.allCases) { Text(verbatim: $0.name).tag($0) } }
                Toggle("Feiertage berücksichtigen", isOn: model.binding(\.work.holidaysEnabled))
                if work.state == .by {
                    Toggle("Mariä Himmelfahrt (je nach Gemeinde)", isOn: model.binding(\.work.regional.mariaeHimmelfahrtBayern))
                    Toggle("Augsburger Friedensfest", isOn: model.binding(\.work.regional.friedensfestAugsburg))
                }
                if work.state == .sn || work.state == .th { Toggle("Fronleichnam (je nach Gemeinde)", isOn: model.binding(\.work.regional.fronleichnamRegional)) }
                NavigationLink("Feiertage ansehen") { holidays }
            }
            Section("Arbeitstage") { WeekdayPicker(selection: model.binding(\.work.workWeekdays)) }
            Section("Wochenende") { WeekdayPicker(selection: model.binding(\.work.weekendDays)) }
            Section { WeekdayPicker(selection: model.binding(\.work.schoolWeekdays)) } header: { Text("Berufsschultage") }
            Section("Besondere Tage") {
                NavigationLink("Freie Tage (\(work.freeDays.count))") { NamedDaysEditor(title: "Freie Tage", days: model.binding(\.work.freeDays), suggestion: "Brückentag") }
                NavigationLink("Zusätzliche Arbeitstage (\(work.extraWorkdays.count))") { NamedDaysEditor(title: "Zusätzliche Arbeitstage", days: model.binding(\.work.extraWorkdays), suggestion: "Sonderschicht") }
                NavigationLink("Persönliche Feiertage (\(work.personalHolidays.count))") { NamedDaysEditor(title: "Persönliche Feiertage", days: model.binding(\.work.personalHolidays), suggestion: "Mein Feiertag") }
            }
            Section { NavigationLink("Schichtplan") { ShiftPlanView() } } footer: { Text("Mit aktivem Schichtplan bestimmt dieser deine Arbeitstage.") }
        }.themedForm().navigationTitle("Arbeitstage & Schichten")
    }

    private var holidays: some View {
        let work = model.settings.work
        return List {
            Stepper(value: $year, in: 2015...2100) { Text(verbatim: String(year)) }
            ForEach(HolidayCalculator.holidays(year: year, state: work.state, regional: work.regional)) { h in LabeledContent(h.name, value: "\(GermanText.shortWeekday(h.day.weekday)), \(GermanText.dayMonth(h.day))") }
        }.themedForm().navigationTitle(work.state.name)
    }
}

struct NamedDaysEditor: View {
    let title: LocalizedStringKey
    @Binding var days: [NamedDay]
    let suggestion: String
    @State private var name = ""
    @State private var day = Day(.now)
    var body: some View {
        Form {
            Section {
                TextField(suggestion, text: $name)
                DayField(title: "Datum", day: $day)
                Button("Hinzufügen", systemImage: "plus") { days = (days + [NamedDay(name: name.isEmpty ? suggestion : name, day: day)]).sorted { $0.day < $1.day }; name = "" }
            }
            Section { ForEach(days) { LabeledContent($0.name, value: GermanText.long($0.day)) }.onDelete { days.remove(atOffsets: $0) } }
        }.themedForm().navigationTitle(title)
    }
}

struct ShiftPlanView: View {
    @Environment(AppModel.self) private var model
    @State private var month = Day(.now).firstOfMonth

    var body: some View {
        let plan = model.settings.work.shiftPlan
        let binding = model.binding(\.work.shiftPlan)
        Form {
            Section { Toggle("Schichtplan verwenden", isOn: binding.isEnabled) }
            Section("Schichten") {
                ForEach(binding.shifts) { $shift in
                    NavigationLink { Form { TextField("Name", text: $shift.name); SymbolField(symbol: $shift.symbol); ColorField(title: "Farbe", hex: $shift.colorHex) }.themedForm().navigationTitle("Schicht") } label: { Label { Text(verbatim: shift.name) } icon: { Image(systemName: shift.symbol).foregroundStyle(Color(hex: shift.colorHex)) } }
                }.onDelete { binding.wrappedValue.shifts.remove(atOffsets: $0) }
                Button("Schicht hinzufügen", systemImage: "plus") {
                    let presets = [Shift(name: "Frühschicht", symbol: "sunrise.fill", colorHex: "#E8A33D"), Shift(name: "Spätschicht", symbol: "sunset.fill", colorHex: "#C4506A"), Shift(name: "Nachtschicht", symbol: "moon.fill", colorHex: "#6C63C7")]
                    binding.wrappedValue.shifts.append(plan.shifts.count < 3 ? presets[plan.shifts.count] : Shift(name: "Schicht \(plan.shifts.count + 1)"))
                }
            }
            if !plan.shifts.isEmpty {
                Section {
                    DayField(title: "Zyklus beginnt am", day: binding.anchorDay)
                    Stepper("Länge: \(plan.cycle.count) Tage", value: Binding(get: { plan.cycle.count }, set: { n in
                        var c = plan.cycle
                        while c.count < n { c.append("") }
                        binding.wrappedValue.cycle = Array(c.prefix(n))
                    }), in: 0...56)
                    ForEach(plan.cycle.indices, id: \.self) { i in
                        picker("Tag \(i + 1) (\(GermanText.shortWeekday(plan.anchorDay.adding(i).weekday)))", Binding(get: { plan.cycle.indices.contains(i) ? plan.cycle[i] : "" }, set: { v in if binding.wrappedValue.cycle.indices.contains(i) { binding.wrappedValue.cycle[i] = v } }))
                    }
                } header: { Text("Wiederkehrender Zyklus") } footer: { Text("Für A/B-Wochen: 14 Tage, beginnend an einem Montag.") }
                Section {
                    HStack {
                        Button("Zurück", systemImage: "chevron.left") { month = month.addingMonths(-1) }
                        Spacer()
                        Text(verbatim: "\(GermanText.months[month.month - 1]) \(String(month.year))").font(.headline)
                        Spacer()
                        Button("Weiter", systemImage: "chevron.right") { month = month.addingMonths(1) }
                    }.labelStyle(.iconOnly).buttonStyle(.borderless)
                    ForEach(0..<month.daysInMonth, id: \.self) { offset in
                        let day = month.adding(offset)
                        picker("\(GermanText.shortWeekday(day.weekday)), \(day.day).", Binding(get: { plan.overrides[day.description] ?? plan.shift(on: day)?.id.uuidString ?? "" }, set: { binding.wrappedValue.overrides[day.description] = $0 }))
                    }
                    Button("Einzelne Änderungen dieses Monats zurücknehmen") { let prefix = String(month.description.prefix(7)); binding.wrappedValue.overrides = plan.overrides.filter { !$0.key.hasPrefix(prefix) } }
                } header: { Text("Monatsplan") } footer: { Text("Änderungen hier gelten nur für den einzelnen Tag.") }
            }
        }.themedForm().navigationTitle("Schichtplan")
    }

    private func picker(_ title: String, _ value: Binding<String>) -> some View {
        Picker(title, selection: value) {
            Text("Frei").tag("")
            ForEach(model.settings.work.shiftPlan.shifts) { Text(verbatim: $0.name).tag($0.id.uuidString) }
        }
    }
}
