import Foundation

/// Lokaler Import und Export kompatibler Kalenderdaten (RFC 5545, Teilmenge).
public enum ICSCalendar {
    public struct ImportResult: Sendable {
        public var events: [PlannerEvent] = []
        /// Titel, deren Wiederholung nicht vollständig übernommen werden konnte.
        public var simplified: [String] = []
        public var skipped = 0
    }

    public static func importEvents(_ text: String, timeZone: TimeZone = .current) -> ImportResult {
        // Zeilenfaltung auflösen.
        let unfolded = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\n ", with: "").replacingOccurrences(of: "\n\t", with: "")
        var result = ImportResult()
        var current: [(name: String, params: String, value: String)]?
        var nested = 0
        for line in unfolded.split(separator: "\n") {
            if line == "BEGIN:VEVENT" {
                current = []
                nested = 0
            } else if line == "END:VEVENT" {
                if let fields = current {
                    if let (event, isExact) = makeEvent(fields, timeZone: timeZone) {
                        result.events.append(event)
                        if !isExact { result.simplified.append(event.title) }
                    } else { result.skipped += 1 }
                }
                current = nil
            } else if current != nil {
                if line.hasPrefix("BEGIN:") { nested += 1 } else if line.hasPrefix("END:") { nested -= 1 } else if nested == 0, let colon = valueSeparator(line) {
                    let head = line[..<colon]
                    let parts = head.split(separator: ";", maxSplits: 1)
                    current?.append((String(parts[0]).uppercased(), parts.count > 1 ? String(parts[1]) : "", String(line[line.index(after: colon)...])))
                }
            }
        }
        return result
    }

    /// Erster Doppelpunkt außerhalb von Anführungszeichen.
    private static func valueSeparator(_ line: Substring) -> Substring.Index? {
        var quoted = false
        for i in line.indices {
            if line[i] == "\"" { quoted.toggle() } else if line[i] == ":", !quoted { return i }
        }
        return nil
    }

    private static func parseDate(_ value: String, params: String, timeZone: TimeZone) -> (day: Day, time: TimeOfDay?)? {
        let digits = value.filter(\.isNumber)
        guard digits.count >= 8, let y = Int(digits.prefix(4)), let m = Int(digits.dropFirst(4).prefix(2)), let d = Int(digits.dropFirst(6).prefix(2)),
              let day = Day(String(format: "%04d-%02d-%02d", y, m, d)) else { return nil }
        guard digits.count >= 12, let h = Int(digits.dropFirst(8).prefix(2)), let min = Int(digits.dropFirst(10).prefix(2)), h < 24, min < 60 else { return (day, nil) }
        var source: TimeZone?
        if value.hasSuffix("Z") { source = TimeZone(secondsFromGMT: 0) }
        for p in params.split(separator: ";") where p.uppercased().hasPrefix("TZID=") {
            source = TimeZone(identifier: p.dropFirst(5).replacingOccurrences(of: "\"", with: ""))
        }
        guard let source else { return (day, TimeOfDay(h, min)) }
        let date = day.date(at: TimeOfDay(h, min), timeZone: source)
        return (Day(date, timeZone: timeZone), TimeOfDay(date, timeZone: timeZone))
    }

    private static func makeEvent(_ fields: [(name: String, params: String, value: String)], timeZone: TimeZone) -> (PlannerEvent, Bool)? {
        func field(_ n: String) -> (name: String, params: String, value: String)? { fields.first { $0.name == n } }
        guard let s = field("DTSTART"), let start = parseDate(s.value, params: s.params, timeZone: timeZone) else { return nil }
        var e = PlannerEvent()
        e.title = field("SUMMARY").map { unescape($0.value) } ?? "Termin"
        e.notes = field("DESCRIPTION").map { unescape($0.value) } ?? ""
        e.location = field("LOCATION").map { unescape($0.value) } ?? ""
        e.day = start.day
        e.externalID = field("UID").map { "ics:" + $0.value + "|" + start.day.description }
        let end = field("DTEND").flatMap { parseDate($0.value, params: $0.params, timeZone: timeZone) }
        if let time = start.time {
            e.start = time
            if let end, let endTime = end.time {
                e.durationMinutes = max(5, start.day.days(until: end.day) * 1440 + endTime.minutes - time.minutes)
            }
        } else {
            e.isAllDay = true
            // DTEND ist bei ganztägigen Ereignissen exklusiv.
            if let end, end.day.adding(-1) > start.day { e.endDay = end.day.adding(-1) }
        }
        var exact = true
        if let r = field("RRULE") {
            let (rule, ok) = parseRule(r.value, start: start.day, timeZone: timeZone)
            exact = ok
            if let rule { e.recurrence = rule }
        }
        for x in fields where x.name == "EXDATE" {
            for v in x.value.split(separator: ",") {
                if let d = parseDate(String(v), params: x.params, timeZone: timeZone) { e.recurrence.exceptions.insert(d.day) }
            }
        }
        return (e, exact)
    }

    static let dayCodes = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]

    static func parseRule(_ value: String, start: Day, timeZone: TimeZone) -> (RecurrenceRule?, Bool) {
        var parts: [String: String] = [:]
        for p in value.split(separator: ";") {
            let kv = p.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2 { parts[kv[0].uppercased()] = kv[1].uppercased() }
        }
        var rule = RecurrenceRule(interval: Int(parts["INTERVAL"] ?? "1") ?? 1)
        var exact = Set(parts.keys).isSubset(of: ["FREQ", "INTERVAL", "BYDAY", "BYMONTHDAY", "UNTIL", "COUNT", "WKST", "BYMONTH"])
        let byDay = (parts["BYDAY"] ?? "").split(separator: ",").map(String.init)
        switch parts["FREQ"] {
        case "DAILY": rule.frequency = .daily
        case "WEEKLY":
            rule.frequency = .weekly
            rule.weekdays = Set(byDay.compactMap { dayCodes.firstIndex(of: String($0.suffix(2))) }.map { $0 + 1 })
        case "MONTHLY":
            if let first = byDay.first, let index = dayCodes.firstIndex(of: String(first.suffix(2))), let n = Int(first.dropLast(2)) ?? Int(parts["BYSETPOS"] ?? "") {
                rule.frequency = .monthlyWeekday
                rule.ordinal = n
                rule.ordinalWeekday = index + 1
                if byDay.count > 1 || !(n == -1 || (1...5).contains(n)) { exact = false }
            } else {
                rule.frequency = .monthlyDays
                let days = (parts["BYMONTHDAY"] ?? "").split(separator: ",").compactMap { Int($0) }
                rule.monthDays = Set(days.map { $0 < 0 ? 31 : $0 })
            }
        case "YEARLY":
            rule.frequency = .yearly
            if !byDay.isEmpty { exact = false }
        default: return (nil, false)
        }
        if let until = parts["UNTIL"], let d = parseDate(until, params: "", timeZone: timeZone) { rule.endDay = d.day }
        if let count = Int(parts["COUNT"] ?? ""), count > 0 {
            var last = start
            var from = start
            for _ in 0..<min(count, 1000) {
                guard let next = rule.next(from: from, start: start) else { break }
                last = next
                from = next.adding(1)
            }
            rule.endDay = last
        }
        return (rule, exact)
    }

    public static func export(_ events: [PlannerEvent], now: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let stamp = f.string(from: now)
        func d(_ day: Day) -> String { day.description.replacingOccurrences(of: "-", with: "") }
        func t(_ day: Day, _ minutes: Int) -> String {
            let time = TimeOfDay(minutes: minutes % 1440)
            return d(day.adding(minutes / 1440)) + String(format: "T%02d%02d00", time.hour, time.minute)
        }
        var lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Tageshain//DE", "CALSCALE:GREGORIAN"]
        for e in events {
            lines += ["BEGIN:VEVENT", "UID:\(e.id.uuidString)", "DTSTAMP:\(stamp)", "SUMMARY:" + escape(e.title)]
            if e.isAllDay {
                lines += ["DTSTART;VALUE=DATE:" + d(e.day), "DTEND;VALUE=DATE:" + d((e.endDay ?? e.day).adding(1))]
            } else {
                lines += ["DTSTART:" + t(e.day, e.start.minutes), "DTEND:" + t(e.day, e.endMinutes)]
            }
            if !e.location.isEmpty { lines.append("LOCATION:" + escape(e.location)) }
            if !e.notes.isEmpty { lines.append("DESCRIPTION:" + escape(e.notes)) }
            if let r = rruleText(e.recurrence) { lines.append("RRULE:" + r) }
            for x in e.recurrence.exceptions.sorted() where e.recurrence.repeats {
                lines.append(e.isAllDay ? "EXDATE;VALUE=DATE:" + d(x) : "EXDATE:" + t(x, e.start.minutes))
            }
            lines.append("END:VEVENT")
        }
        lines.append("END:VCALENDAR")
        return lines.map(fold).joined(separator: "\r\n") + "\r\n"
    }

    static func rruleText(_ r: RecurrenceRule) -> String? {
        var s: String
        switch r.frequency {
        // Persönliche Arbeitstage kennt ICS nicht; exportiert wird nur der erste Termin.
        case .none, .workdays: return nil
        case .daily: s = "FREQ=DAILY"
        case .weekdaysOnly: s = "FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR"
        case .weekly:
            s = "FREQ=WEEKLY"
            if !r.weekdays.isEmpty { s += ";BYDAY=" + r.weekdays.sorted().map { dayCodes[$0 - 1] }.joined(separator: ",") }
        case .monthlyDays:
            s = "FREQ=MONTHLY"
            if !r.monthDays.isEmpty { s += ";BYMONTHDAY=" + r.monthDays.sorted().map { $0 == 31 ? "-1" : "\($0)" }.joined(separator: ",") }
        case .monthlyWeekday: s = "FREQ=MONTHLY;BYDAY=\(r.ordinal)\(dayCodes[r.ordinalWeekday - 1])"
        case .yearly: s = "FREQ=YEARLY"
        }
        if r.interval > 1 { s += ";INTERVAL=\(r.interval)" }
        if let end = r.endDay { s += ";UNTIL=" + end.description.replacingOccurrences(of: "-", with: "") + "T235959" }
        return s
    }

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,").replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: "\\n")
    }

    static func unescape(_ s: String) -> String {
        var out = ""
        var escaped = false
        for c in s {
            if escaped {
                out.append(c == "n" || c == "N" ? "\n" : c)
                escaped = false
            } else if c == "\\" { escaped = true } else { out.append(c) }
        }
        return out
    }

    /// Höchstens 75 Oktette je Zeile.
    static func fold(_ line: String) -> String {
        var out = "", count = 0
        for ch in line {
            let n = String(ch).utf8.count
            if count + n > 74 {
                out += "\r\n "
                count = 1
            }
            out.append(ch)
            count += n
        }
        return out
    }
}
