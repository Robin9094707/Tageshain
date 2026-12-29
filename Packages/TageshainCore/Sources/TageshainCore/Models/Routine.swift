import Foundation

public struct RoutineStep: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var title = ""
    public var minutes = 5
    public init(title: String = "", minutes: Int = 5) {
        self.title = title
        self.minutes = minutes
    }
}

/// Laufender Zustand; wird gespeichert, damit ein Neustart nichts verliert.
public struct RoutineRun: Codable, Hashable, Sendable {
    public var startedAt: Date
    public var stepStartedAt: Date
    public var doneSteps: [UUID] = []
    public var skippedSteps: [UUID] = []
    public var pausedAt: Date?
    public init(now: Date) {
        startedAt = now
        stepStartedAt = now
    }
}

public struct Routine: Record {
    public static let kind = RecordKind.routine
    public var id = UUID()
    public var name = "Neue Routine"
    public var symbol = "sparkles"
    public var colorHex = "#3E7D5A"
    public var steps: [RoutineStep] = []
    /// `nil` = flexible Uhrzeit.
    public var time: TimeOfDay?
    public var startDay = Day(2026, 1, 1)
    public var recurrence = RecurrenceRule(.daily)
    public var notifies = false
    public var pausesOnVacation = false
    public var pausesOnHolidays = false
    public var showsProgress = true
    public var suspendedUntil: Day?
    public var skippedDays: Set<Day> = []
    public var movedTimes: [String: TimeOfDay] = [:]
    public var run: RoutineRun?
    public init() {}

    public var totalMinutes: Int { steps.reduce(0) { $0 + $1.minutes } }

    public func isDue(on day: Day, calendar: WorkCalendar) -> Bool {
        pauseReason(on: day, calendar: calendar) == nil
            && recurrence.occurs(on: day, start: startDay, calendar: calendar)
    }

    public func pauseReason(on day: Day, calendar: WorkCalendar) -> String? {
        if let until = suspendedUntil, day <= until { return "Pausiert bis \(GermanText.dayMonth(until))" }
        if skippedDays.contains(day) { return "Heute ausgesetzt" }
        if pausesOnVacation, let v = calendar.vacation(on: day) { return "Pausiert – \(v.title)" }
        if pausesOnHolidays, let h = calendar.holiday(on: day) { return "Pausiert – \(h.name)" }
        return nil
    }

    public func time(on day: Day) -> TimeOfDay? { movedTimes[day.description] ?? time }

    public var currentStep: RoutineStep? {
        guard let run else { return nil }
        return steps.first { !run.doneSteps.contains($0.id) && !run.skippedSteps.contains($0.id) }
    }

    public var progress: Double {
        guard let run, !steps.isEmpty else { return 0 }
        return Double(run.doneSteps.count + run.skippedSteps.count) / Double(steps.count)
    }

    public static let suggestions: [Routine] = [
        make("Morgenroutine", "sunrise.fill", "#E8A33D", TimeOfDay(6, 30), [("Aufstehen", 5), ("Duschen", 10), ("Zähne putzen", 3), ("Frühstück", 20)]),
        make("Abendroutine", "moon.stars.fill", "#5B5FA8", TimeOfDay(21), [("Morgen vorbereiten", 10), ("Zähne putzen", 3), ("Zur Ruhe kommen", 20)]),
        make("Haushalt", "house.fill", "#C07A2C", nil, [("Lüften", 5), ("Aufräumen", 15), ("Küche", 15)]),
        make("Bewegung", "figure.walk", "#3E7D5A", nil, [("Aufwärmen", 5), ("Bewegung", 20), ("Dehnen", 5)]),
        make("Lernen", "book.fill", "#3B6FB5", nil, [("Vorbereiten", 5), ("Lernen", 25), ("Pause", 5), ("Wiederholen", 10)]),
        make("Persönliche Auszeit", "leaf.fill", "#7A5BB0", nil, [("Durchatmen", 5), ("Zeit für dich", 20)])
    ]

    private static func make(_ name: String, _ symbol: String, _ color: String, _ time: TimeOfDay?, _ steps: [(String, Int)]) -> Routine {
        var r = Routine()
        r.name = name
        r.symbol = symbol
        r.colorHex = color
        r.time = time
        r.steps = steps.map { RoutineStep(title: $0.0, minutes: $0.1) }
        return r
    }
}

public struct RoutineLog: Record {
    public static let kind = RecordKind.routineLog
    public var id = UUID()
    public var routineID = UUID()
    public var day = Day(2026, 1, 1)
    public var doneSteps = 0
    public var totalSteps = 0
    public var finishedAt = Date(timeIntervalSince1970: 0)
    public init() {}
}
