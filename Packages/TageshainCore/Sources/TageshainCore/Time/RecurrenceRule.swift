import Foundation

/// Wiederholungsregel. Bewusst eine flache Struktur (statt enum mit Werten),
/// damit gespeicherte Daten bei Erweiterungen lesbar bleiben.
public struct RecurrenceRule: Codable, Hashable, Sendable {
    public enum Frequency: String, Codable, CaseIterable, Sendable {
        case none, daily, weekly, monthlyDays, monthlyWeekday, yearly, weekdaysOnly, workdays

        public var title: String {
            switch self {
            case .none: "Nie"
            case .daily: "Täglich / alle X Tage"
            case .weekly: "Wöchentlich"
            case .monthlyDays: "Monatlich an Tagen"
            case .monthlyWeekday: "Monatlich am Wochentag"
            case .yearly: "Jährlich"
            case .weekdaysOnly: "Montag bis Freitag"
            case .workdays: "An meinen Arbeitstagen"
            }
        }
    }

    public var frequency: Frequency = .none
    /// Alle X Tage / Wochen / Monate / Jahre.
    public var interval: Int = 1
    /// ISO-Wochentage für `.weekly`. Leer = Wochentag des Startdatums.
    public var weekdays: Set<Int> = []
    /// Monatstage für `.monthlyDays`. Leer = Tag des Startdatums. Zu große Werte gelten als Monatsletzter.
    public var monthDays: Set<Int> = []
    /// 1…4 = erster … vierter, -1 = letzter.
    public var ordinal: Int = 1
    public var ordinalWeekday: Int = 1
    public var endDay: Day?
    public var exceptions: Set<Day> = []

    public init(_ frequency: Frequency = .none, interval: Int = 1, weekdays: Set<Int> = [],
                monthDays: Set<Int> = [], ordinal: Int = 1, ordinalWeekday: Int = 1,
                endDay: Day? = nil, exceptions: Set<Day> = []) {
        self.frequency = frequency
        self.interval = max(1, interval)
        self.weekdays = weekdays
        self.monthDays = monthDays
        self.ordinal = ordinal
        self.ordinalWeekday = ordinalWeekday
        self.endDay = endDay
        self.exceptions = exceptions
    }

    public var repeats: Bool { frequency != .none }

    /// Prüft, ob die Regel an `day` zutrifft. `start` ist der erste mögliche Tag.
    public func occurs(on day: Day, start: Day, calendar: WorkCalendar = WorkCalendar()) -> Bool {
        guard day >= start else { return false }
        if let endDay, day > endDay { return false }
        if exceptions.contains(day) { return false }
        let step = max(1, interval)
        switch frequency {
        case .none:
            return day == start
        case .daily:
            return start.days(until: day) % step == 0
        case .weekly:
            let days = weekdays.isEmpty ? [start.weekday] : weekdays
            let weeks = start.startOfWeek.days(until: day.startOfWeek) / 7
            return days.contains(day.weekday) && weeks % step == 0
        case .monthlyDays:
            guard months(start, day) % step == 0 else { return false }
            let days = monthDays.isEmpty ? [start.day] : monthDays
            return days.contains(day.day) || (day.day == day.daysInMonth && days.contains { $0 > day.day })
        case .monthlyWeekday:
            guard months(start, day) % step == 0, day.weekday == ordinalWeekday else { return false }
            if ordinal < 0 { return day.day + 7 > day.daysInMonth }
            return (day.day - 1) / 7 + 1 == ordinal
        case .yearly:
            guard day.month == start.month, (day.year - start.year) % step == 0 else { return false }
            return day.day == min(start.day, day.daysInMonth)
        case .weekdaysOnly:
            return day.weekday <= 5
        case .workdays:
            return calendar.isWorkday(day)
        }
    }

    private func months(_ a: Day, _ b: Day) -> Int { (b.year - a.year) * 12 + b.month - a.month }

    /// Nächster Termin ab `from` (einschließlich).
    public func next(from: Day, start: Day, calendar: WorkCalendar = WorkCalendar()) -> Day? {
        var day = max(from, start)
        if frequency == .none { return day == start && !exceptions.contains(start) ? start : nil }
        // Begrenzte Suche: schlimmster Fall sind Jahresregeln mit großem Intervall.
        let limit = day.number + (frequency == .yearly ? 366 * max(1, interval) + 366 : 31 * max(12, interval) + 366)
        while day.number <= limit {
            if let endDay, day > endDay { return nil }
            if occurs(on: day, start: start, calendar: calendar) { return day }
            day = day.adding(1)
        }
        return nil
    }

    public func occurrences(in range: ClosedRange<Day>, start: Day, calendar: WorkCalendar = WorkCalendar()) -> [Day] {
        Day.range(max(range.lowerBound, start), range.upperBound)
            .filter { occurs(on: $0, start: start, calendar: calendar) }
    }

    public func summary(start: Day) -> String {
        let step = max(1, interval)
        var text: String
        switch frequency {
        case .none: return "Einmalig"
        case .daily: text = step == 1 ? "Täglich" : "Alle \(step) Tage"
        case .weekly:
            let days = GermanText.weekdayList(weekdays.isEmpty ? [start.weekday] : weekdays)
            text = step == 1 ? "Wöchentlich: \(days)" : "Alle \(step) Wochen: \(days)"
        case .monthlyDays:
            let days = (monthDays.isEmpty ? [start.day] : monthDays).sorted().map { "\($0)." }.joined(separator: ", ")
            text = (step == 1 ? "Monatlich am " : "Alle \(step) Monate am ") + days
        case .monthlyWeekday:
            let names = [1: "ersten", 2: "zweiten", 3: "dritten", 4: "vierten", -1: "letzten"]
            text = "Am \(names[ordinal] ?? "\(ordinal).") \(GermanText.weekday(ordinalWeekday)) im Monat"
        case .yearly: text = step == 1 ? "Jährlich" : "Alle \(step) Jahre"
        case .weekdaysOnly: text = "Montag bis Freitag"
        case .workdays: text = "An Arbeitstagen"
        }
        if let endDay { text += " bis \(GermanText.dayMonth(endDay)) \(endDay.year)" }
        return text
    }
}
