import Foundation

/// Rückwärtsplaner: Aus der Ankunftszeit ergibt sich, wann man womit beginnen und wann man losgehen muss.
public struct Departure: Record {
    public static let kind = RecordKind.departure

    public struct Step: Codable, Hashable, Identifiable, Sendable {
        public var id = UUID()
        public var title = ""
        public var minutes = 10
        public var symbol = "checkmark.circle"
        public init(_ title: String = "", minutes: Int = 10, symbol: String = "checkmark.circle") {
            self.title = title
            self.minutes = minutes
            self.symbol = symbol
        }
    }

    /// Ein Punkt im fertigen Ablauf.
    public struct Moment: Hashable, Identifiable, Sendable {
        public enum Role: Hashable, Sendable { case step(UUID), leave, arrive }
        public var role: Role
        public var title: String
        public var symbol: String
        public var start: Date
        public var end: Date
        public var id: Role { role }
    }

    public var id = UUID()
    public var title = ""
    public var symbol = "figure.walk"
    public var colorHex = "#3B6FB5"
    public var day = Day(2026, 1, 1)
    public var arrival = TimeOfDay(9)
    public var travelMinutes = 20
    /// Luft für Unvorhergesehenes, liegt zwischen Weg und Ankunft.
    public var bufferMinutes = 5
    public var steps: [Step] = []
    public var recurrence = RecurrenceRule()
    public var notifies = true
    /// Abgehakte Schritte; gelten nur für `checkedDay`.
    public var checked: [UUID] = []
    public var checkedDay: Day?
    public init() {}

    public static let suggestions: [Step] = [
        Step("Duschen", minutes: 15, symbol: "shower.fill"), Step("Anziehen", minutes: 10, symbol: "tshirt.fill"),
        Step("Frühstücken", minutes: 20, symbol: "cup.and.saucer.fill"), Step("Tasche packen", minutes: 5, symbol: "bag.fill"),
        Step("Medikamente nehmen", minutes: 5, symbol: "pills.fill"), Step("Mit dem Hund raus", minutes: 20, symbol: "pawprint.fill")
    ]

    public var preparationMinutes: Int { steps.reduce(0) { $0 + max(0, $1.minutes) } }
    public var totalMinutes: Int { preparationMinutes + max(0, travelMinutes) + max(0, bufferMinutes) }

    public func arrivalDate(on day: Day, timeZone: TimeZone = .current) -> Date { day.date(at: arrival, timeZone: timeZone) }
    public func leaveDate(on day: Day, timeZone: TimeZone = .current) -> Date {
        arrivalDate(on: day, timeZone: timeZone).addingTimeInterval(-Double(max(0, travelMinutes) + max(0, bufferMinutes)) * 60)
    }
    public func startDate(on day: Day, timeZone: TimeZone = .current) -> Date {
        arrivalDate(on: day, timeZone: timeZone).addingTimeInterval(-Double(totalMinutes) * 60)
    }

    /// Vollständiger Ablauf eines Tages. Gerechnet wird mit echten Zeitpunkten, daher stimmt er auch über Mitternacht hinweg.
    public func moments(on day: Day, timeZone: TimeZone = .current) -> [Moment] {
        var cursor = startDate(on: day, timeZone: timeZone)
        var result: [Moment] = []
        for step in steps {
            let end = cursor.addingTimeInterval(Double(max(0, step.minutes)) * 60)
            result.append(Moment(role: .step(step.id), title: step.title.isEmpty ? "Schritt" : step.title, symbol: step.symbol, start: cursor, end: end))
            cursor = end
        }
        let arrive = arrivalDate(on: day, timeZone: timeZone)
        result.append(Moment(role: .leave, title: "Losgehen", symbol: "figure.walk", start: cursor, end: arrive))
        result.append(Moment(role: .arrive, title: title.isEmpty ? "Ankommen" : title, symbol: "mappin.circle.fill", start: arrive, end: arrive))
        return result
    }

    /// Nächster Tag, dessen Ankunft noch bevorsteht.
    public func nextDay(now: Date, calendar: WorkCalendar, timeZone: TimeZone = .current) -> Day? {
        let today = Day(now, timeZone: timeZone)
        guard let next = recurrence.next(from: today, start: day, calendar: calendar) else { return nil }
        if arrivalDate(on: next, timeZone: timeZone) > now { return next }
        return recurrence.repeats ? recurrence.next(from: next.adding(1), start: day, calendar: calendar) : nil
    }

    public func isChecked(_ step: UUID, on day: Day) -> Bool { checkedDay == day && checked.contains(step) }

    public mutating func toggle(_ step: UUID, on day: Day) {
        if checkedDay != day { checked = []; checkedDay = day }
        if let i = checked.firstIndex(of: step) { checked.remove(at: i) } else { checked.append(step) }
    }

    /// Was jetzt dran ist: der erste offene Schritt, sonst das Losgehen.
    public func current(on day: Day, now: Date, timeZone: TimeZone = .current) -> Moment? {
        let all = moments(on: day, timeZone: timeZone)
        guard let arrive = all.last, now < arrive.start else { return nil }
        return all.first { if case .step(let id) = $0.role { return !isChecked(id, on: day) } else { return true } }
    }

    /// Minuten Luft: positiv = gut in der Zeit, negativ = hinterher.
    /// Gezählt wird, ob die offenen Schritte vor dem Losgehen noch hineinpassen.
    public func slack(on day: Day, now: Date, timeZone: TimeZone = .current) -> Int {
        let open = steps.filter { !isChecked($0.id, on: day) }.reduce(0) { $0 + max(0, $1.minutes) }
        return Int((leaveDate(on: day, timeZone: timeZone).timeIntervalSince(now) / 60).rounded(.down)) - open
    }
}

/// „Zuletzt gemacht“: merkt sich, wann etwas zuletzt dran war, ganz ohne Termin und ohne Mahnung.
public struct LastTime: Record {
    public static let kind = RecordKind.lastTime
    public var id = UUID()
    public var title = ""
    public var symbol = "arrow.trianglehead.counterclockwise"
    public var colorHex = "#2F8F9D"
    /// Aufsteigend und ohne doppelte Tage.
    public var days: [Day] = []
    /// Eigener Abstand; `nil` = Tageshain lernt ihn aus den Einträgen.
    public var ownRhythm: Int?
    public init() {}
    public init(title: String, symbol: String, colorHex: String = "#2F8F9D") {
        self.title = title
        self.symbol = symbol
        self.colorHex = colorHex
    }

    public static let suggestions: [LastTime] = [
        .init(title: "Bettwäsche gewechselt", symbol: "bed.double.fill", colorHex: "#6C63C7"), .init(title: "Zahnbürste getauscht", symbol: "mouth.fill"),
        .init(title: "Filter gereinigt", symbol: "wind", colorHex: "#5A6B7B"), .init(title: "Beim Friseur gewesen", symbol: "scissors", colorHex: "#C4506A"),
        .init(title: "Blumen gedüngt", symbol: "leaf.fill", colorHex: "#3E7D5A"), .init(title: "Mit Oma telefoniert", symbol: "phone.fill", colorHex: "#C07A2C")
    ]

    public var last: Day? { days.last }

    public mutating func mark(_ day: Day) { days = Array(Set(days + [day]).sorted().suffix(200)) }
    public mutating func remove(_ day: Day) { days.removeAll { $0 == day } }

    /// Mittlerer Abstand der letzten Male. Der Median lässt sich von einem einzelnen Ausreißer nicht stören.
    public var learnedRhythm: Int? {
        let gaps = zip(days, days.dropFirst()).map { $0.days(until: $1) }.suffix(9).sorted()
        guard gaps.count >= 2 else { return nil }
        let middle = gaps.count / 2
        return gaps.count.isMultiple(of: 2) ? Int((Double(gaps[middle - 1] + gaps[middle]) / 2).rounded()) : gaps[middle]
    }
    public var rhythm: Int? { ownRhythm ?? learnedRhythm }

    /// Anteil des üblichen Abstands, der schon vergangen ist; über 1 = länger als sonst.
    public func progress(on today: Day) -> Double? {
        guard let last, let rhythm, rhythm > 0 else { return nil }
        return max(0, Double(last.days(until: today)) / Double(rhythm))
    }

    public func ago(on today: Day) -> String { last.map { Self.ago(days: $0.days(until: today)) } ?? "Noch nie eingetragen" }

    public static func ago(days: Int) -> String {
        switch days {
        case ..<0: "In \(-days) \(days == -1 ? "Tag" : "Tagen")"
        case 0: "Heute"
        case 1: "Gestern"
        case 2..<21: "Vor \(days) Tagen"
        case 21..<61: "Vor \(days / 7) Wochen"
        case 61..<730: "Vor \(days / 30) Monaten"
        default: "Vor \(days / 365) Jahren"
        }
    }

    public static func every(_ days: Int) -> String {
        switch days {
        case 1: "jeden Tag"
        case 7: "jede Woche"
        case let d where d < 28: "alle \(d) Tage"
        case let d where d < 61: "alle \(Int((Double(d) / 7).rounded())) Wochen"
        default: "alle \(Int((Double(days) / 30.4).rounded())) Monate"
        }
    }
}

/// „Wo liegt’s?“: Ort eines Gegenstands, auf Wunsch mit Bild und mit dem Namen, an wen er verliehen ist.
public struct StoredThing: Record {
    public static let kind = RecordKind.storedThing
    public var id = UUID()
    public var title = ""
    public var place = ""
    public var note = ""
    public var symbol = "shippingbox.fill"
    public var colorHex = "#8A6A4F"
    public var lentTo = ""
    public var lentDay: Day?
    public var updatedDay = Day(2026, 1, 1)
    /// Frühere Orte, der jüngste zuerst.
    public var formerPlaces: [String] = []
    public var photoID: UUID?
    public var photoFocus = 0.5
    public var photoFocusX: Double?
    public var photoZoom: Double?
    public init() {}
    public init(title: String, place: String, symbol: String = "shippingbox.fill") {
        self.title = title
        self.place = place
        self.symbol = symbol
    }

    public var isLent: Bool { !lentTo.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Übernimmt Änderungen und merkt sich den vorherigen Ort.
    public func updated(from old: StoredThing?, on day: Day) -> StoredThing {
        var new = self
        new.updatedDay = day
        if let old, old.place != place, !old.place.isEmpty { new.formerPlaces = Array(([old.place] + old.formerPlaces.filter { $0 != old.place && $0 != place }).prefix(5)) }
        if new.isLent { new.lentDay = old?.lentTo == lentTo ? old?.lentDay ?? day : day } else { new.lentDay = nil }
        return new
    }

    /// Alle eingegebenen Wörter müssen irgendwo vorkommen.
    public func matches(_ query: String) -> Bool {
        let text = [title, place, note, lentTo].joined(separator: " ").folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_DE"))
        return query.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_DE")).split(separator: " ").allSatisfy { text.contains($0) }
    }
}

/// Ruhiger Blick am Abend: Was ist noch offen, und passt der Wecker zum ersten Termin?
public struct EveningOutlook: Hashable, Sendable {
    public var tomorrow: Day
    /// Erster Eintrag mit Uhrzeit, ohne Wecker.
    public var first: TimelineItem?
    public var count: Int
    public var alarm: TimeOfDay?
    /// Vorschlag, wenn der Tag früh beginnt und noch kein passender Wecker gestellt ist.
    public var suggestedAlarm: TimeOfDay?

    public init(items: [TimelineItem], tomorrow: Day, preparation: Int = 75) {
        self.tomorrow = tomorrow
        let timed = items.filter { $0.start != nil && $0.source != .alarm }
        first = timed.min { ($0.start!, $0.title) < ($1.start!, $1.title) }
        count = items.filter { $0.source != .alarm }.count
        alarm = items.filter { $0.source == .alarm }.compactMap(\.start).min().map { TimeOfDay(minutes: $0) }
        guard let start = first?.start, start <= 11 * 60 else { return }
        if let alarm, alarm.minutes <= start { return }
        // Auf fünf Minuten nach unten gerundet.
        suggestedAlarm = TimeOfDay(minutes: max(0, start - preparation) / 5 * 5)
    }
}
