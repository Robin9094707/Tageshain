import Foundation

/// Typisierte, vom Benutzer zu bestätigende Aktion. Löschen ist absichtlich nicht vorgesehen.
public enum AssistantAction: Hashable, Sendable {
    case createReminder(title: String, day: Day?, time: TimeOfDay?)
    case createAlarm(AlarmDefinition)
    case startTimer(name: String, minutes: Int)
    case addShopping([ShoppingItem])
    case createRoutine(Routine)
    case planTherapy(segments: Int)

    public var summary: String {
        switch self {
        case .createReminder(let title, let day, let time):
            let when = [day.map(GermanText.long), time.map { "\($0.text) Uhr" }].compactMap { $0 }.joined(separator: ", ")
            return "Erinnerung „\(title)“" + (when.isEmpty ? " ohne Termin" : " – \(when)")
        case .createAlarm(let a):
            var text = "Wecker um \(a.time.text) Uhr, \(a.scheduleText)"
            if a.skipsHolidays { text += ", nicht an Feiertagen" }
            if a.pausesOnVacation { text += ", nicht im Urlaub" }
            return text
        case .startTimer(let name, let minutes): return "Timer „\(name)“ über \(GermanText.duration(minutes: minutes)) starten"
        case .addShopping(let items): return "Auf die Einkaufsliste: " + items.map { [$0.quantityText, $0.name].filter { !$0.isEmpty }.joined(separator: " ") }.joined(separator: ", ")
        case .createRoutine(let r): return "Routine „\(r.name)“ mit \(r.steps.count) Schritten: " + r.steps.map(\.title).joined(separator: ", ")
        case .planTherapy(let n): return "Nächste Therapiestunde in \(n) gleich lange Abschnitte teilen"
        }
    }
}

public enum AssistantQuery: Hashable, Sendable {
    case today, day(Day), nextAlarm, nextTherapy, freeSlots(Day), shopping
}

public enum AssistantIntent: Hashable, Sendable {
    case action(AssistantAction), query(AssistantQuery), unknown
}

/// Regelbasiertes Verstehen einfacher deutscher Sätze – funktioniert auf jedem Gerät ohne KI.
public enum GermanCommandParser {
    public static func parse(_ input: String, now: Date, timeZone: TimeZone = .current) -> AssistantIntent {
        let text = input.trimmingCharacters(in: CharacterSet(charactersIn: " .!?\n„“\""))
        let t = text.lowercased()
        let today = Day(now, timeZone: timeZone)
        func has(_ words: String...) -> Bool { words.contains { t.contains($0) } }
        let isQuestion = input.contains("?") || ["was ", "wann ", "welche", "wie ", "zeig", "habe ich", "hilf"].contains { t.hasPrefix($0) }

        if has("freie zeit", "zeitfenster", "freie stunde") { return .query(.freeSlots(day(in: t, today: today) ?? today)) }
        if isQuestion {
            if has("wecker", "klingel") { return .query(.nextAlarm) }
            if has("therapie") { return .query(.nextTherapy) }
            if has("einkauf") { return .query(.shopping) }
            if let d = day(in: t, today: today), d != today { return .query(.day(d)) }
            if has("heute", "steht", "tag", "erinnerung", "termin") { return .query(.today) }
        }
        if has("timer") || (has("minuten") && has("starte")) {
            guard let minutes = duration(in: t) else { return .unknown }
            return .action(.startTimer(name: "Timer", minutes: minutes))
        }
        if has("wecker", "weck mich", "wecke mich") {
            guard let time = time(in: t) else { return .unknown }
            return .action(.createAlarm(alarm(from: t, time: time, now: now, today: today, timeZone: timeZone)))
        }
        if has("therapie"), has("abschnitt", "teile") {
            return .action(.planTherapy(segments: min(max(firstNumber(in: t) ?? 3, 1), 12)))
        }
        if has("routine"), let template = Routine.suggestions.first(where: { t.contains($0.name.lowercased()) }) {
            var r = template
            r.startDay = today
            return .action(.createRoutine(r))
        }
        if has("einkauf") {
            let items = ShoppingParser.parse(shoppingText(text))
            return items.isEmpty ? .unknown : .action(.addShopping(items))
        }
        if has("erinner", "aufgabe", "notiere") {
            let time = time(in: t)
            var d = day(in: t, today: today)
            if d == nil, let time { d = AlarmPlanner.resolvedOnceDay(time: time, now: now, timeZone: timeZone) }
            return .action(.createReminder(title: reminderTitle(text), day: d, time: time))
        }
        return .unknown
    }

    // MARK: Bausteine

    static let numberWords = ["ein": 1, "eine": 1, "einen": 1, "zwei": 2, "drei": 3, "vier": 4, "fünf": 5, "sechs": 6, "sieben": 7, "acht": 8, "neun": 9, "zehn": 10]

    static func firstNumber(in t: String) -> Int? {
        for w in t.split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            if let n = Int(w) ?? numberWords[String(w)], !["ein", "eine", "einen"].contains(String(w)) { return n }
        }
        return nil
    }

    static func groups(_ pattern: String, _ t: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
        return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: t).map { String(t[$0]) } ?? "" }
    }

    static func time(in t: String) -> TimeOfDay? {
        func make(_ hour: String, _ minute: String) -> TimeOfDay? {
            guard var h = Int(hour), h < 24 else { return nil }
            let m = Int(minute) ?? 0
            guard m < 60 else { return nil }
            if h < 12, t.contains("abends") || t.contains("nachmittags") { h += 12 }
            return TimeOfDay(h, m)
        }
        if let g = groups("halb ([0-9]{1,2})\\b", t), let h = Int(g[1]), (1...24).contains(h) { return TimeOfDay(h - 1, 30) }
        if let g = groups("\\b([0-9]{1,2})[:.]([0-9]{2})\\b", t) { return make(g[1], g[2]) }
        if let g = groups("\\b([0-9]{1,2})\\s*uhr(?:\\s*([0-9]{1,2}))?", t) { return make(g[1], g[2]) }
        if let g = groups("\\bum ([0-9]{1,2})\\b", t) { return make(g[1], "") }
        return nil
    }

    static func duration(in t: String) -> Int? {
        var total = 0
        if t.contains("halbe stunde") || t.contains("halbstündig") { total += 30 }
        if let g = groups("([0-9]+|ein|eine|einen|zwei|drei|vier)[\\s-]*stunde", t) { total += (Int(g[1]) ?? numberWords[g[1]] ?? 0) * 60 }
        if let g = groups("([0-9]+|eine|zwei|drei|vier|fünf|sechs|sieben|acht|neun|zehn)[\\s-]*min", t) { total += Int(g[1]) ?? numberWords[g[1]] ?? 0 }
        return (1...1439).contains(total) ? total : nil
    }

    static func day(in t: String, today: Day) -> Day? {
        if t.contains("übermorgen") { return today.adding(2) }
        // „morgens“, „Morgenroutine“ und „heute Morgen“ meinen nicht den nächsten Tag.
        if groups("\\bmorgen\\b", t) != nil, !t.contains("heute morgen"), !t.contains("guten morgen") { return today.adding(1) }
        if t.contains("heute") { return today }
        if let g = groups("\\b([0-9]{1,2})\\.\\s?([0-9]{1,2})\\.(?:\\s?([0-9]{4}))?", t), let d = Int(g[1]), let m = Int(g[2]), (1...12).contains(m) {
            func valid(_ y: Int) -> Day? { d >= 1 && d <= Day.daysInMonth(year: y, month: m) ? Day(y, m, d) : nil }
            if let y = Int(g[3]) { return valid(y) }
            if let this = valid(today.year), this >= today { return this }
            return valid(today.year + 1)
        }
        for (i, name) in GermanText.weekdays.enumerated() where groups("\\b\(name.lowercased())\\b", t) != nil {
            let delta = (i + 1 - today.weekday + 7) % 7
            return today.adding(delta == 0 ? 7 : delta)
        }
        return nil
    }

    static func weekdays(in t: String) -> Set<Int> {
        let names = GermanText.weekdays.map { $0.lowercased() }
        func index(_ s: String) -> Int? { names.firstIndex { s.hasPrefix($0) }.map { $0 + 1 } }
        if let g = groups("([a-zäöü]+tags?|mittwochs?|sonnabends?)\\s*(?:bis|-|–)\\s*([a-zäöü]+tags?|mittwochs?)", t), let a = index(g[1]), let b = index(g[2]) {
            return a <= b ? Set(a...b) : Set(a...7).union(1...b)
        }
        // Nur wiederkehrende Formen („montags“, „jeden Montag“).
        return Set(names.enumerated().filter { t.contains($0.element + "s") || t.contains("jeden \($0.element)") }.map { $0.offset + 1 })
    }

    static func alarm(from t: String, time: TimeOfDay, now: Date, today: Day, timeZone: TimeZone) -> AlarmDefinition {
        var a = AlarmDefinition(name: "Wecker", time: time)
        let days = weekdays(in: t)
        if t.contains("täglich") || t.contains("jeden tag") {
            a.schedule = .daily
        } else if t.contains("wochenende") {
            a.schedule = .weekend
        } else if t.contains("werktag") || days == Set(1...5) {
            a.schedule = .workweek
        } else if t.contains("arbeitstag") {
            a.schedule = .workdays
        } else if !days.isEmpty {
            a.schedule = .weekdays
            a.weekdays = days
        } else {
            a.onceDay = day(in: t, today: today) ?? AlarmPlanner.resolvedOnceDay(time: time, now: now, timeZone: timeZone)
        }
        let excludes = t.contains("außer") || t.contains("nicht")
        a.skipsHolidays = excludes && t.contains("feiertag")
        a.pausesOnVacation = excludes && t.contains("urlaub")
        return a
    }

    static func shoppingText(_ text: String) -> String {
        for pattern in ["(?i)einkaufsliste mit ", "(?i)einkaufsliste:? "] {
            if let r = text.range(of: pattern, options: .regularExpression), r.upperBound < text.endIndex { return String(text[r.upperBound...]) }
        }
        var s = text
        for pattern in ["(?i)^(bitte )?(setze|setz|füge|schreibe|schreib|pack)\\s+", "(?i)\\s*(auf|zu|zur|in)\\s+(die|der|meine|meiner)?\\s*(tageshain-)?einkaufsliste.*$"] {
            s = s.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        return s
    }

    static func reminderTitle(_ text: String) -> String {
        var s = text
        if let r = s.range(of: "(?i)\\b(daran,?|an:?|für|dass|:)\\s+", options: .regularExpression), r.upperBound < s.endIndex,
           s[..<r.lowerBound].lowercased().contains("erinner") || s[..<r.lowerBound].lowercased().contains("aufgabe") {
            s = String(s[r.upperBound...])
        }
        for pattern in ["(?i)^(bitte )?(erstelle|erinnere mich|neue|notiere)\\s*", "(?i)\\b(eine |die )?(erinnerung|aufgabe)\\b", "(?i)\\b(heute|übermorgen|morgen)\\b",
                        "(?i)\\b(um|gegen)?\\s*[0-9]{1,2}([:.][0-9]{2})?\\s*uhr(\\s*[0-9]{2})?", "(?i)\\bum [0-9]{1,2}([:.][0-9]{2})?\\b",
                        "(?i)\\b(am )?[0-9]{1,2}\\.\\s?[0-9]{1,2}\\.([0-9]{4})?", "(?i)\\b(am )?(montag|dienstag|mittwoch|donnerstag|freitag|samstag|sonntag)\\b"] {
            s = s.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        s = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " ,.:"))
        return s.isEmpty ? "Erinnerung" : s.prefix(1).uppercased() + s.dropFirst()
    }
}
