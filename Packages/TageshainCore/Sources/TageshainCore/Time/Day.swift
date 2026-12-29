import Foundation

/// Ein Kalendertag ohne Uhrzeit und ohne Zeitzone (gregorianisch).
/// Alle Planungsregeln rechnen mit `Day`, damit Zeitumstellungen und
/// Zeitzonenwechsel Tage niemals verschieben können.
public struct Day: Hashable, Comparable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(_ year: Int, _ month: Int, _ day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    /// Fortlaufende Tagesnummer (1970-01-01 = 0).
    public var number: Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = (month + 9) % 12
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    public init(number: Int) {
        let z = number + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        self.init(yoe + era * 400 + (m <= 2 ? 1 : 0), m, d)
    }

    /// ISO-Wochentag: 1 = Montag … 7 = Sonntag.
    public var weekday: Int {
        let r = (number + 3) % 7
        return (r < 0 ? r + 7 : r) + 1
    }

    public var firstOfMonth: Day { Day(year, month, 1) }
    public var startOfWeek: Day { adding(1 - weekday) }
    public var daysInMonth: Int { Day.daysInMonth(year: year, month: month) }

    public static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 2: return isLeap(year) ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    public static func isLeap(_ y: Int) -> Bool { (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }

    public func adding(_ days: Int) -> Day { Day(number: number + days) }

    public func addingMonths(_ months: Int) -> Day {
        let total = year * 12 + (month - 1) + months
        let y = Int((Double(total) / 12).rounded(.down))
        let m = total - y * 12 + 1
        return Day(y, m, min(day, Day.daysInMonth(year: y, month: m)))
    }

    public func days(until other: Day) -> Int { other.number - number }

    /// ISO-8601-Kalenderwoche.
    public var isoWeek: Int {
        let thursday = startOfWeek.adding(3)
        return (thursday.number - Day(thursday.year, 1, 1).number) / 7 + 1
    }

    public func date(at time: TimeOfDay = .midnight, timeZone: TimeZone = .current) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = DateComponents(year: year, month: month, day: day, hour: time.hour, minute: time.minute)
        // Existiert die Uhrzeit wegen der Zeitumstellung nicht, wählt Foundation den nächsten gültigen Moment.
        return calendar.date(from: c) ?? Date(timeIntervalSince1970: Double(number) * 86_400)
    }

    public static func < (l: Day, r: Day) -> Bool { l.number < r.number }

    public static func range(_ from: Day, _ to: Day) -> [Day] {
        guard from <= to else { return [] }
        return (from.number...to.number).map(Day.init(number:))
    }
}

extension Day: Codable, CustomStringConvertible, LosslessStringConvertible {
    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public init?(_ string: String) {
        let parts = string.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), parts[2] >= 1,
              parts[2] <= Day.daysInMonth(year: parts[0], month: parts[1]) else { return nil }
        self.init(parts[0], parts[1], parts[2])
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let s = try c.decode(String.self)
        guard let d = Day(s) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Ungültiges Datum")
        }
        self = d
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(description)
    }
}

/// Uhrzeit in Minuten seit Mitternacht (Wanduhrzeit).
public struct TimeOfDay: Hashable, Comparable, Sendable, Codable {
    public var minutes: Int

    public init(minutes: Int) { self.minutes = min(max(minutes, 0), 1439) }
    public init(_ hour: Int, _ minute: Int = 0) { self.init(minutes: hour * 60 + minute) }

    public init(_ date: Date, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.hour, .minute], from: date)
        self.init(c.hour ?? 0, c.minute ?? 0)
    }

    public static let midnight = TimeOfDay(minutes: 0)
    public var hour: Int { minutes / 60 }
    public var minute: Int { minutes % 60 }
    public var text: String { String(format: "%02d:%02d", hour, minute) }

    public static func < (l: TimeOfDay, r: TimeOfDay) -> Bool { l.minutes < r.minutes }

    public init(from decoder: Decoder) throws {
        self.init(minutes: try decoder.singleValueContainer().decode(Int.self))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(minutes)
    }
}

/// Deutsche Bezeichnungen, unabhängig von der Systemsprache testbar.
public enum GermanText {
    public static let weekdays = ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]
    public static let shortWeekdays = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
    public static let months = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli",
                                "August", "September", "Oktober", "November", "Dezember"]

    public static func weekday(_ iso: Int) -> String { weekdays[min(max(iso, 1), 7) - 1] }
    public static func shortWeekday(_ iso: Int) -> String { shortWeekdays[min(max(iso, 1), 7) - 1] }
    public static func dayMonth(_ d: Day) -> String { "\(d.day). \(months[d.month - 1])" }
    public static func long(_ d: Day) -> String { "\(weekday(d.weekday)), \(dayMonth(d)) \(d.year)" }

    public static func relative(_ d: Day, today: Day) -> String {
        switch today.days(until: d) {
        case 0: return "Heute"
        case 1: return "Morgen"
        case 2: return "Übermorgen"
        case -1: return "Gestern"
        case 3...6: return weekday(d.weekday)
        default: return d.year == today.year ? "\(shortWeekday(d.weekday)), \(dayMonth(d))" : "\(dayMonth(d)) \(d.year)"
        }
    }

    public static func duration(minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return "\(m) Min." }
        return m == 0 ? "\(h) Std." : "\(h) Std. \(m) Min."
    }

    public static func weekdayList(_ days: Set<Int>) -> String {
        if days.isEmpty { return "Keine Tage" }
        if days == Set(1...7) { return "Täglich" }
        if days == Set(1...5) { return "Mo–Fr" }
        if days == [6, 7] { return "Wochenende" }
        return days.sorted().map(shortWeekday).joined(separator: ", ")
    }
}
