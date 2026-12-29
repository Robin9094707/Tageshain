import SwiftUI
import TageshainCore

extension Binding where Value == Day {
    var date: Binding<Date> { Binding<Date>(get: { wrappedValue.date() }, set: { wrappedValue = Day($0) }) }
}

extension Binding where Value == TimeOfDay {
    var date: Binding<Date> { Binding<Date>(get: { Day(.now).date(at: wrappedValue) }, set: { wrappedValue = TimeOfDay($0) }) }
}

extension Binding {
    /// Schalter für optionale Werte.
    func isPresent<W>(default value: @autoclosure @escaping () -> W) -> Binding<Bool> where Value == W? {
        Binding<Bool>(get: { wrappedValue != nil }, set: { wrappedValue = $0 ? (wrappedValue ?? value()) : nil })
    }

    func unwrapped<W>(or value: W) -> Binding<W> where Value == W? {
        Binding<W>(get: { wrappedValue ?? value }, set: { wrappedValue = $0 })
    }
}

struct DayField: View {
    let title: LocalizedStringKey
    @Binding var day: Day
    var body: some View { DatePicker(title, selection: $day.date, displayedComponents: .date) }
}

struct TimeField: View {
    let title: LocalizedStringKey
    @Binding var time: TimeOfDay
    var body: some View { DatePicker(title, selection: $time.date, displayedComponents: .hourAndMinute) }
}

/// Datum, das sich ein- und ausschalten lässt.
struct OptionalDayField: View {
    let title: LocalizedStringKey
    @Binding var day: Day?
    var body: some View {
        Toggle(title, isOn: $day.isPresent(default: Day(.now)))
        if day != nil { DayField(title: "Datum", day: $day.unwrapped(or: Day(.now))) }
    }
}

struct OptionalTimeField: View {
    let title: LocalizedStringKey
    @Binding var time: TimeOfDay?
    var fallback = TimeOfDay(9)
    var body: some View {
        Toggle(title, isOn: $time.isPresent(default: fallback))
        if time != nil { TimeField(title: "Uhrzeit", time: $time.unwrapped(or: fallback)) }
    }
}

struct DurationStepper: View {
    let title: LocalizedStringKey
    @Binding var minutes: Int
    var range = 5...1440
    var step = 5
    var body: some View {
        Stepper(value: $minutes, in: range, step: step) {
            LabeledContent(title) { Text(verbatim: GermanText.duration(minutes: minutes)) }
        }
    }
}

struct LeadTimePicker: View {
    @Binding var minutes: [Int]
    var atStart: LocalizedStringKey = "Zum Zeitpunkt"
    static let options = [0, 5, 10, 15, 30, 60, 120, 1440, 2880]

    var body: some View {
        DisclosureGroup {
            ForEach(Self.options, id: \.self) { option in
                Toggle(isOn: Binding(get: { minutes.contains(option) }, set: { on in
                    if on { minutes = (minutes + [option]).sorted() } else { minutes.removeAll { $0 == option } }
                })) { if option == 0 { Text(atStart) } else { Text(verbatim: Self.label(option)) } }
            }
        } label: {
            LabeledContent("Erinnern") {
                Text(verbatim: minutes.isEmpty ? "Aus" : minutes.count == 1 && minutes[0] == 0 ? "Pünktlich" : "\(minutes.count) ×")
            }
        }
    }

    static func label(_ m: Int) -> String { m % 1440 == 0 ? (m == 1440 ? "1 Tag vorher" : "\(m / 1440) Tage vorher") : "\(GermanText.duration(minutes: m)) vorher" }
}

/// Gemeinsamer Editor für Wiederholungen.
struct RecurrenceEditor: View {
    @Binding var rule: RecurrenceRule
    let start: Day

    var body: some View {
        Picker("Wiederholen", selection: $rule.frequency) {
            ForEach(RecurrenceRule.Frequency.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) }
        }
        switch rule.frequency {
        case .daily: interval("Tag", "Tage")
        case .weekly:
            interval("Woche", "Wochen")
            WeekdayPicker(selection: Binding(get: { rule.weekdays.isEmpty ? [start.weekday] : rule.weekdays }, set: { rule.weekdays = $0 }))
        case .monthlyDays:
            interval("Monat", "Monate")
            MonthDayPicker(selection: Binding(get: { rule.monthDays.isEmpty ? [start.day] : rule.monthDays }, set: { rule.monthDays = $0 }))
        case .monthlyWeekday:
            Picker("Welcher", selection: $rule.ordinal) {
                Text("Erster").tag(1)
                Text("Zweiter").tag(2)
                Text("Dritter").tag(3)
                Text("Vierter").tag(4)
                Text("Letzter").tag(-1)
            }
            Picker("Wochentag", selection: $rule.ordinalWeekday) {
                ForEach(1...7, id: \.self) { Text(verbatim: GermanText.weekday($0)).tag($0) }
            }
        case .yearly: interval("Jahr", "Jahre")
        case .none, .weekdaysOnly, .workdays: EmptyView()
        }
        if rule.repeats {
            OptionalDayField(title: "Endet", day: $rule.endDay)
            NavigationLink {
                DaySetEditor(title: "Ausnahmen", days: $rule.exceptions, hint: "An diesen Tagen findet nichts statt.")
            } label: { LabeledContent("Ausnahmen", value: "\(rule.exceptions.count)") }
            Text(verbatim: rule.summary(start: start)).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func interval(_ one: String, _ many: String) -> some View {
        Stepper(value: $rule.interval, in: 1...99) {
            LabeledContent("Abstand", value: rule.interval == 1 ? "1 \(one)" : "\(rule.interval) \(many)")
        }
    }
}

struct MonthDayPicker: View {
    @Binding var selection: Set<Int>
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
            ForEach(1...31, id: \.self) { day in
                let isOn = selection.contains(day)
                Button { if isOn { selection.remove(day) } else { selection.insert(day) } } label: {
                    Text(verbatim: "\(day)").font(.footnote.weight(.medium)).frame(maxWidth: .infinity, minHeight: 34)
                        .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                        .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), in: Circle())
                }
                .buttonStyle(.plain).accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

struct DaySetEditor: View {
    let title: LocalizedStringKey
    @Binding var days: Set<Day>
    var hint: LocalizedStringKey
    @State private var new = Day(.now)

    var body: some View {
        Form {
            Section {
                DayField(title: "Datum", day: $new)
                Button("Hinzufügen", systemImage: "plus") { days.insert(new) }
            } footer: { Text(hint) }
            Section {
                ForEach(days.sorted(), id: \.self) { Text(verbatim: GermanText.long($0)) }
                    .onDelete { offsets in
                        let sorted = days.sorted()
                        offsets.forEach { days.remove(sorted[$0]) }
                    }
            }
        }
        .themedForm().navigationTitle(title)
    }
}

/// Standardrahmen für Editoren mit Abbrechen und Sichern.
struct EditorFrame<Content: View>: View {
    let title: LocalizedStringKey
    var canSave = true
    let onSave: () -> Void
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form { content }
                .themedForm()
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Abbrechen", systemImage: "xmark", role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Sichern", systemImage: "checkmark") {
                            onSave()
                            Haptics.play(.selection)
                            dismiss()
                        }
                        .disabled(!canSave).accessibilityIdentifier("save")
                    }
                }
        }
        .interactiveDismissDisabled()
    }
}

struct CategoryPicker: View {
    @Binding var selection: UUID?
    @Environment(AppModel.self) private var model
    var body: some View {
        Picker("Kategorie", selection: $selection) {
            Text("Keine").tag(UUID?.none)
            ForEach(model.categories) { c in Label(c.name, systemImage: c.symbol).tag(UUID?.some(c.id)) }
        }
    }
}

struct OptionalColorField: View {
    @Binding var hex: String?
    let fallback: String
    var body: some View {
        Toggle("Eigene Farbe", isOn: $hex.isPresent(default: fallback))
        if hex != nil { ColorField(title: "Farbe", hex: $hex.unwrapped(or: fallback)) }
    }
}
