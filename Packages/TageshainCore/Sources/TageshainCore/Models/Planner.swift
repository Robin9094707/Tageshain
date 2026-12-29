import Foundation

public struct PlannerEvent: Record {
    public static let kind = RecordKind.event
    public enum Style: String, Codable, CaseIterable, Sendable {
        case event, block, pause, household
        public var title: String {
            switch self {
            case .event: "Termin"
            case .block: "Zeitblock"
            case .pause: "Pause"
            case .household: "Haushalt"
            }
        }
    }

    public var id = UUID()
    public var title = ""
    public var notes = ""
    public var location = ""
    public var style: Style = .event
    public var day = Day(2026, 1, 1)
    /// Letzter Tag bei mehrtägigen ganztägigen Ereignissen.
    public var endDay: Day?
    public var isAllDay = false
    public var start = TimeOfDay(9)
    public var durationMinutes = 60
    public var categoryID: UUID?
    public var colorHex: String?
    public var symbol = "calendar"
    public var recurrence = RecurrenceRule()
    /// Minuten vor Beginn. Bei ganztägigen Ereignissen zählt `eveningBefore`.
    public var leadMinutes: [Int] = []
    public var eveningBefore = false
    public var eveningTime = TimeOfDay(19)
    public var completedDays: Set<Day> = []
    public var alarmID: UUID?
    public var routineID: UUID?
    public var reminderID: UUID?
    public var externalID: String?

    public init() {}
    public init(title: String, day: Day, start: TimeOfDay, duration: Int, style: Style = .event) {
        self.title = title
        self.day = day
        self.start = start
        durationMinutes = duration
        self.style = style
    }

    public var endMinutes: Int { start.minutes + durationMinutes }
    public var timeText: String {
        isAllDay ? "Ganztägig" : "\(start.text)–\(TimeOfDay(minutes: endMinutes % 1440).text)"
    }

    public func occurs(on date: Day, calendar: WorkCalendar) -> Bool {
        if recurrence.repeats { return recurrence.occurs(on: date, start: day, calendar: calendar) }
        return day <= date && date <= (isAllDay ? endDay ?? day : day)
    }

    /// Verschiebt nur ein einzelnes Vorkommen: Die Serie erhält eine Ausnahme, das Vorkommen wird eigenständig.
    public func detachingOccurrence(on date: Day) -> (series: PlannerEvent, single: PlannerEvent) {
        var series = self
        series.recurrence.exceptions.insert(date)
        var single = self
        single.id = UUID()
        single.recurrence = RecurrenceRule()
        single.day = date
        single.completedDays = completedDays.intersection([date])
        return (series, single)
    }
}

public struct DayTemplate: Record {
    public static let kind = RecordKind.dayTemplate
    public struct Entry: Codable, Hashable, Sendable {
        /// 0 bei Tagesvorlagen, 0…6 bei Wochenvorlagen.
        public var dayOffset: Int
        public var event: PlannerEvent
    }
    public var id = UUID()
    public var name = "Vorlage"
    public var isWeek = false
    public var entries: [Entry] = []
    public init() {}

    public static func make(name: String, isWeek: Bool, from start: Day, events: [PlannerEvent], calendar: WorkCalendar) -> DayTemplate {
        var t = DayTemplate()
        t.name = name
        t.isWeek = isWeek
        for offset in 0..<(isWeek ? 7 : 1) {
            for event in events where event.occurs(on: start.adding(offset), calendar: calendar) {
                t.entries.append(Entry(dayOffset: offset, event: PlannerLogic.standaloneCopy(event, on: start.adding(offset))))
            }
        }
        return t
    }

    public func instantiate(from start: Day) -> [PlannerEvent] {
        entries.map { PlannerLogic.standaloneCopy($0.event, on: start.adding($0.dayOffset)) }
    }
}

public enum PlannerLogic {
    public struct Slot: Hashable, Sendable {
        public let start: Int
        public let end: Int
        public var minutes: Int { end - start }
        public var text: String { "\(TimeOfDay(minutes: start).text)–\(end >= 1440 ? "24:00" : TimeOfDay(minutes: end).text)" }
    }

    static func standaloneCopy(_ event: PlannerEvent, on day: Day) -> PlannerEvent {
        var copy = event
        copy.id = UUID()
        copy.day = day
        if event.isAllDay, let end = event.endDay, !event.recurrence.repeats { copy.endDay = day.adding(event.day.days(until: end)) }
        copy.recurrence = RecurrenceRule()
        copy.completedDays = []
        copy.externalID = nil
        copy.alarmID = nil
        return copy
    }

    public static func duplicate(day: Day, to target: Day, events: [PlannerEvent], calendar: WorkCalendar) -> [PlannerEvent] {
        events.filter { $0.occurs(on: day, calendar: calendar) && !($0.isAllDay && $0.endDay != nil) }
            .map { standaloneCopy($0, on: target) }
    }

    public static func events(on day: Day, in events: [PlannerEvent], calendar: WorkCalendar) -> [PlannerEvent] {
        events.filter { $0.occurs(on: day, calendar: calendar) }
            .sorted { ($0.isAllDay ? -1 : $0.start.minutes, $0.title) < ($1.isAllDay ? -1 : $1.start.minutes, $1.title) }
    }

    /// IDs aller Ereignisse, die sich (einschließlich Puffer) überschneiden.
    public static func conflicts(_ events: [PlannerEvent], buffer: Int = 0) -> Set<UUID> {
        let timed = events.filter { !$0.isAllDay }.sorted { $0.start < $1.start }
        var result: Set<UUID> = []
        for (i, a) in timed.enumerated() {
            for b in timed.dropFirst(i + 1) {
                if b.start.minutes >= a.endMinutes + buffer { break }
                result.insert(a.id)
                result.insert(b.id)
            }
        }
        return result
    }

    public static func freeSlots(_ events: [PlannerEvent], from: Int = 8 * 60, to: Int = 21 * 60, minimum: Int = 30) -> [Slot] {
        guard from < to else { return [] }
        var cursor = from
        var slots: [Slot] = []
        for e in events.filter({ !$0.isAllDay }).sorted(by: { $0.start < $1.start }) {
            let start = min(e.start.minutes, to)
            if start - cursor >= minimum { slots.append(Slot(start: cursor, end: start)) }
            cursor = max(cursor, e.endMinutes)
        }
        if to - cursor >= minimum { slots.append(Slot(start: cursor, end: to)) }
        return slots
    }

    /// Verteilt sich überschneidende Ereignisse auf Spalten für die Timeline.
    public static func columns(_ events: [PlannerEvent]) -> [UUID: (column: Int, count: Int)] {
        let timed = events.filter { !$0.isAllDay }.sorted { ($0.start, -$0.durationMinutes) < ($1.start, -$1.durationMinutes) }
        var result: [UUID: (column: Int, count: Int)] = [:]
        var cluster: [(id: UUID, column: Int)] = []
        var ends: [Int] = []
        func close() {
            for item in cluster { result[item.id] = (item.column, max(1, ends.count)) }
            cluster = []
            ends = []
        }
        for e in timed {
            if let latest = ends.max(), e.start.minutes >= latest { close() }
            let end = max(e.endMinutes, e.start.minutes + 15)
            if let free = ends.firstIndex(where: { $0 <= e.start.minutes }) {
                ends[free] = end
                cluster.append((e.id, free))
            } else {
                ends.append(end)
                cluster.append((e.id, ends.count - 1))
            }
        }
        close()
        return result
    }
}
