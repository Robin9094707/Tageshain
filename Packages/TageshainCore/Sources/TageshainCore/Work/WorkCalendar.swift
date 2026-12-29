import Foundation

public struct Vacation: Record {
    public static let kind = RecordKind.vacation
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case vacation, timeOff
        public var title: String { self == .vacation ? "Urlaub" : "Persönliche Auszeit" }
    }

    public var id = UUID()
    public var title = "Urlaub"
    public var type: Kind = .vacation
    public var startDay = Day(2026, 1, 1)
    public var endDay = Day(2026, 1, 1)
    public var notes = ""
    public var location = ""
    /// Schlüssel eines importierten Kalendereintrags zur Vermeidung von Dubletten.
    public var externalID: String?

    public init() {}
    public init(title: String, start: Day, end: Day, kind: Kind = .vacation) {
        self.title = title
        startDay = start
        endDay = max(start, end)
        type = kind
    }

    public func contains(_ day: Day) -> Bool { startDay <= day && day <= endDay }
    public var dayCount: Int { startDay.days(until: endDay) + 1 }

    public enum Phase: Hashable, Sendable {
        case upcoming(days: Int), running(day: Int, of: Int), past
    }

    public func phase(today: Day) -> Phase {
        if today < startDay { return .upcoming(days: today.days(until: startDay)) }
        if today > endDay { return .past }
        return .running(day: startDay.days(until: today) + 1, of: dayCount)
    }
}

public struct Shift: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var name = "Frühschicht"
    public var symbol = "sunrise.fill"
    public var colorHex = "#E8A33D"
    public init() {}
    public init(id: UUID = UUID(), name: String, symbol: String = "sunrise.fill", colorHex: String = "#E8A33D") {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.colorHex = colorHex
    }
}

/// Wiederkehrender Schichtzyklus mit Einzeltag-Ausnahmen (deckt A/B-Wochen und Monatspläne ab).
public struct ShiftPlan: Codable, Hashable, Sendable {
    public var isEnabled = false
    public var shifts: [Shift] = []
    public var anchorDay = Day(2026, 1, 5)
    /// Schicht-ID je Zyklustag; leerer Text = frei.
    public var cycle: [String] = []
    /// Einzelne Tage: Schlüssel "JJJJ-MM-TT", Wert Schicht-ID oder leer = frei.
    public var overrides: [String: String] = [:]
    public init() {}

    public func shift(on day: Day) -> Shift? {
        guard isEnabled else { return nil }
        if let value = overrides[day.description] { return shifts.first { $0.id.uuidString == value } }
        guard !cycle.isEmpty else { return nil }
        let r = anchorDay.days(until: day) % cycle.count
        let value = cycle[r < 0 ? r + cycle.count : r]
        return shifts.first { $0.id.uuidString == value }
    }
}

public struct NamedDay: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var name = "Freier Tag"
    public var day = Day(2026, 1, 1)
    public init() {}
    public init(name: String, day: Day) {
        self.name = name
        self.day = day
    }
}

/// Vom Benutzer gepflegte Regeln, welche Tage Arbeitstage sind.
public struct WorkSettings: Codable, Hashable, Sendable {
    public var state: FederalState = .nw
    public var holidaysEnabled = true
    public var regional = RegionalHolidayOptions()
    public var workWeekdays: Set<Int> = [1, 2, 3, 4, 5]
    public var weekendDays: Set<Int> = [6, 7]
    public var schoolWeekdays: Set<Int> = []
    public var freeDays: [NamedDay] = []
    public var extraWorkdays: [NamedDay] = []
    /// Persönliche Feiertage, die sich jährlich wiederholen.
    public var personalHolidays: [NamedDay] = []
    public var shiftPlan = ShiftPlan()
    public init() {}
}

/// Zentrale Auskunft „Was für ein Tag ist das?“ für alle Module.
public struct WorkCalendar: Sendable {
    public var settings: WorkSettings
    public var vacations: [Vacation]

    public init(settings: WorkSettings = WorkSettings(), vacations: [Vacation] = []) {
        self.settings = settings
        self.vacations = vacations
    }

    public func holiday(on day: Day) -> Holiday? {
        guard settings.holidaysEnabled else { return nil }
        return HolidayCache.shared.holiday(on: day, state: settings.state, regional: settings.regional)
    }

    public func personalHoliday(on day: Day) -> NamedDay? {
        settings.personalHolidays.first { $0.day.month == day.month && $0.day.day == day.day }
    }

    public func freeDay(on day: Day) -> NamedDay? { settings.freeDays.first { $0.day == day } }

    public func vacation(on day: Day, kind: Vacation.Kind? = nil) -> Vacation? {
        vacations.first { $0.contains(day) && (kind == nil || $0.type == kind) }
    }

    public func isWeekend(_ day: Day) -> Bool { settings.weekendDays.contains(day.weekday) }
    public func isSchoolDay(_ day: Day) -> Bool {
        settings.schoolWeekdays.contains(day.weekday) && holiday(on: day) == nil && vacation(on: day) == nil
    }

    /// Regulärer Arbeitstag nach Wochenplan bzw. Schichtplan – ohne Berücksichtigung von Urlaub und Feiertagen.
    public func isScheduledWorkday(_ day: Day) -> Bool {
        if settings.extraWorkdays.contains(where: { $0.day == day }) { return true }
        if freeDay(on: day) != nil { return false }
        if settings.shiftPlan.isEnabled { return settings.shiftPlan.shift(on: day) != nil }
        return settings.workWeekdays.contains(day.weekday)
    }

    public func isWorkday(_ day: Day) -> Bool { nonWorkReason(day) == nil }

    /// Verständliche Begründung, warum an diesem Tag nicht gearbeitet wird; `nil` = Arbeitstag.
    public func nonWorkReason(_ day: Day) -> String? {
        if settings.extraWorkdays.contains(where: { $0.day == day }) { return nil }
        if let v = vacation(on: day) { return v.title }
        if let f = freeDay(on: day) { return f.name }
        if let p = personalHoliday(on: day) { return p.name }
        if !settings.shiftPlan.isEnabled, let h = holiday(on: day) { return h.name }
        return isScheduledWorkday(day) ? nil : (settings.shiftPlan.isEnabled ? "Schichtfrei" : "Kein Arbeitstag")
    }
}

