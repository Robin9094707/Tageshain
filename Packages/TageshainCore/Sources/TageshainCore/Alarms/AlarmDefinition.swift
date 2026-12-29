import Foundation

public struct WakeTask: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case none, math, mathSeries, typeText, numberOrder, memory, colorPattern
        public var title: String {
            switch self {
            case .none: "Keine Aufgabe"
            case .math: "Eine Rechenaufgabe"
            case .mathSeries: "Mehrere Rechenaufgaben"
            case .typeText: "Text abtippen"
            case .numberOrder: "Zahlen der Reihe nach"
            case .memory: "Gedächtnis"
            case .colorPattern: "Farbmuster"
            }
        }
    }
    public enum Difficulty: Int, Codable, CaseIterable, Sendable {
        case veryEasy = 0, easy, medium, hard
        public var title: String { ["Sehr einfach", "Einfach", "Mittel", "Schwer"][rawValue] }
    }

    public static let maxFollowUps = 5
    public var kind: Kind = .none
    public var difficulty: Difficulty = .easy
    /// Begrenzte Folgealarme, solange das Aufwachen nicht bestätigt wurde.
    public var followUps = 2
    public var followUpMinutes = 3
    public init() {}
    public var isActive: Bool { kind != .none }
}

public struct AlarmDefinition: Record {
    public static let kind = RecordKind.alarm

    public enum Schedule: String, Codable, CaseIterable, Sendable {
        case once, daily, weekdays, workweek, weekend, workdays, interval, abWeeks, shifts, dates
        public var title: String {
            switch self {
            case .once: "Einmalig"
            case .daily: "Täglich"
            case .weekdays: "Ausgewählte Wochentage"
            case .workweek: "Montag bis Freitag"
            case .weekend: "Am Wochenende"
            case .workdays: "An meinen Arbeitstagen"
            case .interval: "Alle X Tage"
            case .abWeeks: "A/B-Wochen"
            case .shifts: "Nach Schichtplan"
            case .dates: "Einzelne Tage (Monatsplan)"
            }
        }
    }

    public var id = UUID()
    public var name = "Wecker"
    public var time = TimeOfDay(7)
    public var isEnabled = true
    public var schedule: Schedule = .once
    public var onceDay: Day?
    public var weekdays: Set<Int> = [1, 2, 3, 4, 5]
    /// Abweichende Uhrzeit je Wochentag ("1"…"7").
    public var weekdayTimes: [String: TimeOfDay] = [:]
    public var weekBWeekdays: Set<Int> = []
    public var weekBTime = TimeOfDay(7)
    public var intervalDays = 2
    /// Start für Intervalle bzw. ein Tag der A-Woche.
    public var anchorDay = Day(2026, 1, 5)
    /// Schicht-ID → Uhrzeit.
    public var shiftTimes: [String: TimeOfDay] = [:]
    /// "JJJJ-MM-TT" → Uhrzeit.
    public var dateTimes: [String: TimeOfDay] = [:]
    public var startDay: Day?
    public var endDay: Day?

    public var isTemporary = false
    public var skipsHolidays = false
    /// Feiertage, an denen trotz `skipsHolidays` geklingelt wird.
    public var ringOnHolidays: Set<HolidayKind> = []
    public var pausesOnVacation = false
    public var pausesOnTimeOff = false
    public var onlyWorkdays = false
    public var skippedDays: Set<Day> = []

    public var snoozeMinutes = 9
    public var allowsSnooze = true
    /// Dateiname im Bundle; leer = Systemton.
    public var sound = ""
    public var colorHex = "#E8A33D"
    public var symbol = "alarm.fill"
    public var group = ""
    public var wakeTask = WakeTask()
    /// Tage, an denen das Aufwachen bestätigt wurde.
    public var confirmedDays: Set<Day> = []

    public init() {}
    public init(name: String, time: TimeOfDay = TimeOfDay(7), schedule: Schedule = .once) {
        self.name = name
        self.time = time
        self.schedule = schedule
    }

    public func duplicated() -> AlarmDefinition {
        var copy = self
        copy.id = UUID()
        copy.confirmedDays = []
        copy.skippedDays = []
        return copy
    }

    public var scheduleText: String {
        switch schedule {
        case .once: return onceDay.map { GermanText.dayMonth($0) } ?? "Einmalig"
        case .weekdays: return GermanText.weekdayList(weekdays)
        case .interval: return intervalDays == 1 ? "Täglich" : "Alle \(intervalDays) Tage"
        case .dates: return "\(dateTimes.count) Termine"
        default: return schedule.title
        }
    }
}

public struct AlarmHistoryEntry: Record {
    public static let kind = RecordKind.alarmHistory
    public var id = UUID()
    public var name = ""
    public var firedAt = Date(timeIntervalSince1970: 0)
    public init() {}
}
