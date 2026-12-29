import Foundation

/// Ein Eintrag der Zeitleiste, unabhängig davon, woher er stammt.
public struct TimelineItem: Hashable, Identifiable, Sendable {
    public enum Source: String, Hashable, Sendable { case event, reminder, alarm, routine, commitment, therapy, departure }
    public var id: String { "\(source.rawValue)-\(sourceID)" }
    public var source: Source
    public var sourceID: UUID
    public var title: String
    public var symbol: String
    /// Eigene Farbe; `nil` = Farbe der Kategorie oder des Designs.
    public var colorHex: String?
    /// Minuten seit Mitternacht; `nil` = ganztägig.
    public var start: Int?
    /// 0 = Zeitpunkt ohne Dauer.
    public var minutes = 0
    public var isDone = false

    public init(source: Source, sourceID: UUID, title: String, symbol: String, colorHex: String? = nil, start: Int? = nil, minutes: Int = 0, isDone: Bool = false) {
        self.source = source
        self.sourceID = sourceID
        self.title = title
        self.symbol = symbol
        self.colorHex = colorHex
        self.start = start
        self.minutes = minutes
        self.isDone = isDone
    }

    public var end: Int { (start ?? 0) + minutes }
    public var timeText: String {
        guard let start else { return "Ganztägig" }
        return minutes > 0 ? "\(TimeOfDay(minutes: start).text)–\(TimeOfDay(minutes: end % 1440).text)" : TimeOfDay(minutes: start).text
    }
}

public enum TimelineBuilder {
    public struct Input: Sendable {
        public var events: [PlannerEvent] = []
        public var reminders: [Reminder] = []
        public var alarms: [AlarmDefinition] = []
        public var routines: [Routine] = []
        public var commitments: [Commitment] = []
        public var therapy: [TherapySession] = []
        public var departures: [Departure] = []
        public init() {}
    }

    /// Alles an einem Tag, Ganztägiges zuerst, danach nach Uhrzeit.
    public static func items(on day: Day, _ input: Input, calendar: WorkCalendar) -> [TimelineItem] {
        var result = input.events.filter { $0.occurs(on: day, calendar: calendar) }.map { e in
            TimelineItem(source: .event, sourceID: e.id, title: e.title, symbol: e.symbol, colorHex: e.colorHex,
                         start: e.isAllDay ? nil : e.start.minutes, minutes: e.isAllDay ? 0 : e.durationMinutes, isDone: e.completedDays.contains(day))
        }
        for r in input.reminders where r.trashedAt == nil && !r.isArchived {
            guard let due = r.dueDay else { continue }
            let isDone = r.completedDays.contains(day) && (r.recurrence.repeats || due == day)
            let isOpen = r.isActive && (due == day || (r.recurrence.repeats && day > due && r.recurrence.occurs(on: day, start: r.startDay ?? due, calendar: calendar)))
            guard isDone || isOpen else { continue }
            result.append(TimelineItem(source: .reminder, sourceID: r.id, title: r.title, symbol: r.symbol, colorHex: r.colorHex, start: r.dueTime?.minutes, isDone: isDone && !isOpen))
        }
        for a in input.alarms where a.isEnabled {
            if case .rings(let time) = AlarmPlanner.decision(a, on: day, calendar: calendar) {
                result.append(TimelineItem(source: .alarm, sourceID: a.id, title: a.name, symbol: a.symbol, colorHex: a.colorHex, start: time.minutes))
            }
        }
        for r in input.routines where r.isDue(on: day, calendar: calendar) {
            result.append(TimelineItem(source: .routine, sourceID: r.id, title: r.name, symbol: r.symbol, colorHex: r.colorHex, start: r.time(on: day)?.minutes, minutes: r.time(on: day) == nil ? 0 : r.totalMinutes))
        }
        for c in input.commitments {
            let state = c.state(on: day, calendar: calendar)
            guard state != .notDue else { continue }
            result.append(TimelineItem(source: .commitment, sourceID: c.id, title: c.title, symbol: c.symbol, colorHex: c.colorHex, start: c.time.minutes, isDone: state != .open))
        }
        for s in input.therapy where s.occurs(on: day, calendar: calendar) {
            result.append(TimelineItem(source: .therapy, sourceID: s.id, title: s.title, symbol: "person.2.fill", start: s.start.minutes, minutes: s.durationMinutes))
        }
        for d in input.departures where d.recurrence.occurs(on: day, start: d.day, calendar: calendar) || (!d.recurrence.repeats && d.day == day) {
            // Beginnt die Vorbereitung am Vortag, zeigt der Tag selbst sie ab Mitternacht.
            let start = max(0, d.arrival.minutes - d.totalMinutes)
            result.append(TimelineItem(source: .departure, sourceID: d.id, title: d.title.isEmpty ? "Losgehen" : d.title, symbol: d.symbol, colorHex: d.colorHex, start: start, minutes: d.arrival.minutes - start))
        }
        return result.sorted { ($0.start ?? -1, $0.title, $0.id) < ($1.start ?? -1, $1.title, $1.id) }
    }

    /// Spalten für gleichzeitige Einträge. `minimum` ist die Höhe eines Zeitpunkts in Minuten.
    public static func columns(_ items: [TimelineItem], minimum: Int = 30) -> [String: (column: Int, count: Int)] {
        let timed = items.filter { $0.start != nil }.sorted { ($0.start!, -$0.minutes, $0.id) < ($1.start!, -$1.minutes, $1.id) }
        var result: [String: (column: Int, count: Int)] = [:]
        var cluster: [(id: String, column: Int)] = []
        var ends: [Int] = []
        func close() {
            for item in cluster { result[item.id] = (item.column, max(1, ends.count)) }
            cluster = []
            ends = []
        }
        for item in timed {
            let start = item.start!, end = start + max(minimum, item.minutes)
            if let last = ends.max(), start >= last { close() }
            let column = ends.firstIndex { $0 <= start } ?? ends.count
            if column == ends.count { ends.append(end) } else { ends[column] = end }
            cluster.append((item.id, column))
        }
        close()
        return result
    }
}
