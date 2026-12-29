import Foundation

/// Etwas, bei dem man dranbleiben möchte. Tageshain fragt an den gewählten Tagen nach, bis eine Antwort da ist.
/// „Heute nicht“ ist immer eine gültige Antwort.
public struct Commitment: Record {
    public static let kind = RecordKind.commitment

    /// So wird bestätigt, dass es wirklich erledigt ist.
    public enum Confirmation: String, Codable, CaseIterable, Sendable {
        case tap, hold, phrase
        public var title: String {
            switch self {
            case .tap: "Antippen"
            case .hold: "Gedrückt halten"
            case .phrase: "Satz eintippen"
            }
        }
        public var detail: String {
            switch self {
            case .tap: "Ein Tipp genügt, auch direkt in der Mitteilung oder im Widget."
            case .hold: "Du hältst den Knopf drei Sekunden lang. Das geht nur in der App."
            case .phrase: "Du tippst einen Satz ab, zum Beispiel „Ich habe wirklich geduscht“. Das geht nur in der App."
            }
        }
    }

    public struct Entry: Codable, Hashable, Sendable {
        public var day: Day
        /// `false` bedeutet „Heute nicht“.
        public var isDone: Bool
        public var at: Date
        public init(day: Day, isDone: Bool, at: Date) {
            self.day = day
            self.isDone = isDone
            self.at = at
        }
    }

    public enum State: Hashable, Sendable { case notDue, open, done, skipped }

    public var id = UUID()
    public var title = ""
    public var symbol = "checkmark.seal.fill"
    public var colorHex = "#2F8F9D"
    public var startDay = Day(2026, 1, 1)
    public var recurrence = RecurrenceRule(.daily)
    public var time = TimeOfDay(18)
    public var confirmation: Confirmation = .hold
    /// Eigener Satz für `.phrase`; leer = automatisch aus dem Titel.
    public var phrase = ""
    /// Weitere Nachfragen nach der ersten Erinnerung.
    public var repeats = 3
    public var repeatMinutes = 30
    public var isPaused = false
    public var pausesOnVacation = false
    public var isTimeSensitive = false
    public var snoozedUntil: Date?
    public var entries: [Entry] = []
    public init() {}

    public var requiredPhrase: String {
        let own = phrase.trimmingCharacters(in: .whitespaces)
        return own.isEmpty ? "Ich habe das wirklich gemacht" : own
    }

    public func entry(on day: Day) -> Entry? { entries.last { $0.day == day } }

    public func isDue(on day: Day, calendar: WorkCalendar) -> Bool {
        guard !isPaused, !(pausesOnVacation && calendar.vacation(on: day) != nil) else { return false }
        return recurrence.occurs(on: day, start: startDay, calendar: calendar)
    }

    public func state(on day: Day, calendar: WorkCalendar) -> State {
        if let entry = entry(on: day) { return entry.isDone ? .done : .skipped }
        return isDue(on: day, calendar: calendar) ? .open : .notDue
    }

    public mutating func answer(on day: Day, isDone: Bool, now: Date) {
        entries.removeAll { $0.day == day }
        entries = Array((entries + [Entry(day: day, isDone: isDone, at: now)]).suffix(800))
        snoozedUntil = nil
    }

    public mutating func clearAnswer(on day: Day) { entries.removeAll { $0.day == day } }

    /// Minuten seit Mitternacht für alle Nachfragen eines Tages, nie über Mitternacht hinaus.
    public var askMinutes: [Int] {
        (0...max(0, repeats)).map { time.minutes + $0 * max(5, repeatMinutes) }.filter { $0 < 1440 }
    }

    /// Erledigt und vorgesehen im Zeitraum. Offene Angaben von heute zählen noch nicht mit.
    public func tally(in range: ClosedRange<Day>, today: Day, calendar: WorkCalendar) -> (done: Int, due: Int) {
        var done = 0, due = 0
        for day in Day.range(range.lowerBound, range.upperBound) {
            switch state(on: day, calendar: calendar) {
            case .done: done += 1; due += 1
            case .skipped: due += 1
            case .open: if day < today { due += 1 }
            case .notDue: break
            }
        }
        return (done, due)
    }
}
