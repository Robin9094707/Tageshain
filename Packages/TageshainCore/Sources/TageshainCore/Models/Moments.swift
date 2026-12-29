import Foundation

/// Ein Tag, auf den man sich freut.
public struct Countdown: Record {
    public static let kind = RecordKind.countdown
    public var id = UUID()
    public var title = ""
    public var day = Day(2026, 1, 1)
    public var symbol = "star.fill"
    public var colorHex = "#C07A2C"
    public var repeatsYearly = false
    /// Genaue Uhrzeit; `nil` = der ganze Tag zählt.
    public var time: TimeOfDay?
    /// Beginn der Vorfreude für den Fortschrittsring.
    public var startDay: Day?
    public var photoID: UUID?
    /// Senkrechter Bildausschnitt: 0 = oben, 1 = unten.
    public var photoFocus = 0.5
    /// Waagerechter Ausschnitt und Vergrößerung; `nil` = Mitte und volle Größe. Optional, damit alte Widget-Daten lesbar bleiben.
    public var photoFocusX: Double?
    public var photoZoom: Double?
    public var unit: Unit = .days
    /// Mitteilung am Tag selbst und am Vortag.
    public var notifies = false
    public init() {}

    public enum Unit: String, Codable, CaseIterable, Sendable {
        case days, weeks, hours
        public var title: String {
            switch self {
            case .days: "Tage"
            case .weeks: "Wochen und Tage"
            case .hours: "Tage und Stunden"
            }
        }
    }

    public func target(from today: Day, timeZone: TimeZone = .current) -> Date? { next(from: today)?.date(at: time ?? .midnight, timeZone: timeZone) }

    /// Große Zahl und Beschriftung, passend zur gewählten Einheit.
    public func display(now: Date, timeZone: TimeZone = .current) -> (value: String, label: String)? {
        let today = Day(now, timeZone: timeZone)
        guard let day = next(from: today) else { return nil }
        let days = today.days(until: day)
        if days == 0, time == nil { return ("0", "Heute ist es so weit") }
        let seconds = max(0, (target(from: today, timeZone: timeZone) ?? now).timeIntervalSince(now))
        if days == 0 || unit == .hours {
            let total = Int(seconds / 3600)
            if total == 0 { return seconds > 0 ? ("\(max(1, Int(seconds / 60)))", "Minuten") : ("0", "Heute ist es so weit") }
            return total < 24 ? ("\(total)", total == 1 ? "Stunde" : "Stunden") : ("\(total / 24)", (total / 24 == 1 ? "Tag" : "Tage") + ", \(total % 24) Std.")
        }
        if unit == .weeks, days >= 7 { return ("\(days / 7)", (days / 7 == 1 ? "Woche" : "Wochen") + (days % 7 == 0 ? "" : days % 7 == 1 ? ", 1 Tag" : ", \(days % 7) Tage")) }
        return ("\(days)", days == 1 ? "Tag" : "Tage")
    }

    /// Anteil der bereits vergangenen Wartezeit, 0 bis 1.
    public func progress(on today: Day) -> Double {
        guard let day = next(from: today) else { return 1 }
        // Jährliche Tage zählen ab dem letzten Mal, einmalige ab dem Eintragen.
        let begin = startDay.flatMap { $0 <= today && (!repeatsYearly || $0.days(until: day) <= 366) ? $0 : nil } ?? (repeatsYearly ? day.addingMonths(-12) : today)
        let total = begin.days(until: day)
        return total <= 0 ? 1 : min(max(Double(begin.days(until: today)) / Double(total), 0), 1)
    }

    /// Nächstes Datum ab `today`. Einmalige Tage in der Vergangenheit ergeben `nil`; der 29. Februar weicht auf den 28. aus.
    public func next(from today: Day) -> Day? {
        guard repeatsYearly, day < today else { return day >= today ? day : nil }
        func inYear(_ year: Int) -> Day { Day(year, day.month, min(day.day, Day.daysInMonth(year: year, month: day.month))) }
        let candidate = inYear(today.year)
        return candidate >= today ? candidate : inYear(today.year + 1)
    }

    public static func text(days: Int) -> String {
        switch days {
        case 0: "Heute ist es so weit"
        case 1: "Morgen"
        default: "Noch \(days) Tage"
        }
    }
}

/// Atemrhythmus mit festen Phasen in Sekunden.
public struct BreathPattern: Hashable, Identifiable, Sendable {
    public enum Step: Hashable, Sendable {
        case inhale, hold, exhale, rest
        public var title: String {
            switch self {
            case .inhale: "Einatmen"
            case .hold, .rest: "Halten"
            case .exhale: "Ausatmen"
            }
        }
    }
    public struct Moment: Hashable, Sendable {
        public let step: Step
        /// Verbleibende ganze Sekunden der Phase, mindestens 1.
        public let remaining: Int
        /// Größe der Blüte: 0 = ausgeatmet, 1 = eingeatmet.
        public let fullness: Double
        /// Fortlaufende Nummer der Phase, z. B. für haptische Signale.
        public let index: Int
    }

    public let id: String
    public let title: String
    public let detail: String
    let steps: [(step: Step, seconds: Double)]

    public var cycle: Double { steps.reduce(0) { $0 + $1.seconds } }

    public func moment(at elapsed: Double) -> Moment {
        let time = max(0, elapsed)
        let round = Int(time / cycle)
        var rest = time - Double(round) * cycle
        for (i, item) in steps.enumerated() {
            if rest < item.seconds || i == steps.count - 1 {
                let progress = min(rest / item.seconds, 1)
                // Weiches Anlaufen und Ausklingen.
                let eased = (1 - cos(progress * .pi)) / 2
                let fullness = switch item.step { case .inhale: eased; case .hold: 1.0; case .exhale: 1 - eased; case .rest: 0.0 }
                return Moment(step: item.step, remaining: max(1, Int((item.seconds - rest).rounded(.up))), fullness: fullness, index: round * steps.count + i)
            }
            rest -= item.seconds
        }
        return Moment(step: .inhale, remaining: 1, fullness: 0, index: 0)
    }

    /// Dauer auf ganze Atemzüge gerundet, damit die Übung nie mitten im Einatmen endet.
    public func length(minutes: Int) -> Double { max(1, (Double(minutes) * 60 / cycle).rounded()) * cycle }

    public static let all: [BreathPattern] = [
        .init(id: "calm", title: "Ruhig", detail: "4 ein, 6 aus", steps: [(.inhale, 4), (.exhale, 6)]),
        .init(id: "box", title: "Gleichmäßig", detail: "4 ein, 4 halten, 4 aus, 4 halten", steps: [(.inhale, 4), (.hold, 4), (.exhale, 4), (.rest, 4)]),
        .init(id: "evening", title: "Abend", detail: "4 ein, 7 halten, 8 aus", steps: [(.inhale, 4), (.hold, 7), (.exhale, 8)])
    ]

    public static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    public func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// Wochenrückblick als kleiner Hain. Nur Erledigtes zählt; es gibt keine Serien und keine Ziele.
public struct GroveWeek: Hashable, Sendable {
    public let start: Day
    /// Montag bis Sonntag.
    public let tasks: [Int]
    public let routines: [Int]
    public let commitments: [Int]

    public init(containing day: Day, reminders: [Reminder], logs: [RoutineLog], commitments: [Commitment] = []) {
        let first = day.startOfWeek
        var tasks = Array(repeating: 0, count: 7), routines = tasks, kept = tasks
        for r in reminders where r.trashedAt == nil {
            for d in r.completedDays { let i = first.days(until: d); if (0..<7).contains(i) { tasks[i] += 1 } }
        }
        for l in logs where l.doneSteps > 0 { let i = first.days(until: l.day); if (0..<7).contains(i) { routines[i] += 1 } }
        for c in commitments { for e in c.entries where e.isDone { let i = first.days(until: e.day); if (0..<7).contains(i) { kept[i] += 1 } } }
        start = first
        self.tasks = tasks
        self.routines = routines
        self.commitments = kept
    }

    public var counts: [Int] { (0..<7).map { tasks[$0] + routines[$0] + commitments[$0] } }
    public var total: Int { counts.reduce(0, +) }
}
