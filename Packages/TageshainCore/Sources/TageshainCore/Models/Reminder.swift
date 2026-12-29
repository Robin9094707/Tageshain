import Foundation

public enum Priority: Int, Codable, CaseIterable, Comparable, Sendable {
    case none = 0, low = 1, medium = 2, high = 3
    public static func < (l: Priority, r: Priority) -> Bool { l.rawValue < r.rawValue }
    public var title: String {
        switch self {
        case .none: "Keine"
        case .low: "Niedrig"
        case .medium: "Mittel"
        case .high: "Hoch"
        }
    }
}

public struct Subtask: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var title = ""
    public var isDone = false
    public init(title: String = "") { self.title = title }
}

public struct ItemCategory: Record {
    public static let kind = RecordKind.category
    public var id = UUID()
    public var name = "Neue Kategorie"
    public var symbol = "leaf.fill"
    public var colorHex = "#3E7D5A"
    public var order = 0
    public init() {}
    public init(id: String, name: String, symbol: String, colorHex: String, order: Int) {
        self.id = UUID(uuidString: id) ?? UUID()
        self.name = name
        self.symbol = symbol
        self.colorHex = colorHex
        self.order = order
    }

    /// Mitgelieferte Kategorien mit festen IDs.
    public static let defaults: [ItemCategory] = [
        .init(id: "7A6E0001-0000-4000-8000-000000000001", name: "Persönlich", symbol: "person.fill", colorHex: "#3E7D5A", order: 0),
        .init(id: "7A6E0001-0000-4000-8000-000000000002", name: "Arbeit", symbol: "briefcase.fill", colorHex: "#3B6FB5", order: 1),
        .init(id: "7A6E0001-0000-4000-8000-000000000003", name: "Haushalt", symbol: "house.fill", colorHex: "#C07A2C", order: 2),
        .init(id: "7A6E0001-0000-4000-8000-000000000004", name: "Gesundheit", symbol: "heart.fill", colorHex: "#C4506A", order: 3),
        .init(id: "7A6E0001-0000-4000-8000-000000000005", name: "Freizeit", symbol: "figure.walk", colorHex: "#7A5BB0", order: 4)
    ]
    public static let householdID = UUID(uuidString: "7A6E0001-0000-4000-8000-000000000003")!
}

public struct Reminder: Record {
    public static let kind = RecordKind.reminder
    public var id = UUID()
    public var title = ""
    public var details = ""
    public var notes = ""
    public var startDay: Day?
    public var dueDay: Day?
    public var dueTime: TimeOfDay?
    public var priority: Priority = .none
    public var categoryID: UUID?
    public var colorHex: String?
    public var symbol = "checklist"
    public var subtasks: [Subtask] = []
    public var tags: [String] = []
    public var recurrence = RecurrenceRule()
    public var placeID: UUID?
    public var notifies = true
    /// Minuten vor der Fälligkeit; 0 = zum Zeitpunkt.
    public var leadMinutes: [Int] = [0]
    public var isTimeSensitive = false
    public var snoozedUntil: Date?
    public var isCompleted = false
    public var completedAt: Date?
    public var completedDays: [Day] = []
    public var isArchived = false
    public var trashedAt: Date?
    public var createdAt = Date(timeIntervalSince1970: 0)
    public var updatedAt = Date(timeIntervalSince1970: 0)
    public var routineID: UUID?
    public var eventID: UUID?
    /// Kennung aus Apple Erinnerungen (nur lokale Kopie).
    public var externalID: String?
    public var importNote: String?

    public init() {}
    public init(title: String, dueDay: Day? = nil, dueTime: TimeOfDay? = nil, recurrence: RecurrenceRule = .init()) {
        self.title = title
        self.dueDay = dueDay
        self.dueTime = dueTime
        self.recurrence = recurrence
    }

    public var isActive: Bool { !isCompleted && !isArchived && trashedAt == nil }

    public func isOverdue(now: Date, timeZone: TimeZone = .current) -> Bool {
        guard isActive, let dueDay else { return false }
        if let dueTime { return dueDay.date(at: dueTime, timeZone: timeZone) < now }
        return dueDay < Day(now, timeZone: timeZone)
    }

    /// Erledigt die Erinnerung. Wiederkehrende Erinnerungen rücken zum nächsten Termin vor.
    public mutating func complete(now: Date, calendar: WorkCalendar, timeZone: TimeZone = .current) {
        let today = Day(now, timeZone: timeZone)
        snoozedUntil = nil
        completedAt = now
        completedDays = Array((completedDays + [today]).suffix(400))
        if recurrence.repeats, let due = dueDay,
           let next = recurrence.next(from: max(due.adding(1), today.adding(due >= today ? 1 : 0)),
                                      start: startDay ?? due, calendar: calendar) {
            startDay = startDay ?? due
            dueDay = next
            for i in subtasks.indices { subtasks[i].isDone = false }
        } else {
            isCompleted = true
        }
    }

    public mutating func reopen() {
        isCompleted = false
        completedAt = nil
        completedDays = Array(completedDays.dropLast())
    }

    public mutating func moveToTomorrow(now: Date, timeZone: TimeZone = .current) {
        // Der Rhythmus einer Serie bleibt am ursprünglichen Startdatum verankert.
        if recurrence.repeats, startDay == nil { startDay = dueDay }
        dueDay = Day(now, timeZone: timeZone).adding(1)
        snoozedUntil = nil
    }

    public func duplicated() -> Reminder {
        var copy = self
        copy.id = UUID()
        copy.externalID = nil
        copy.isCompleted = false
        copy.completedAt = nil
        copy.completedDays = []
        copy.trashedAt = nil
        copy.isArchived = false
        copy.subtasks = subtasks.map { Subtask(title: $0.title) }
        return copy
    }
}

public enum ReminderGrouping {
    public enum Section: String, CaseIterable, Sendable {
        case overdue, today, tomorrow, week, later, undated
        public var title: String {
            switch self {
            case .overdue: "Noch offen"
            case .today: "Heute"
            case .tomorrow: "Morgen"
            case .week: "Nächste 7 Tage"
            case .later: "Später"
            case .undated: "Ohne Datum"
            }
        }
    }

    public enum Sort: String, Codable, CaseIterable, Sendable {
        case due, priority, title, created
        public var title: String {
            switch self {
            case .due: "Fälligkeit"
            case .priority: "Priorität"
            case .title: "Titel"
            case .created: "Erstellungsdatum"
            }
        }
    }

    public static func section(_ r: Reminder, now: Date, timeZone: TimeZone = .current) -> Section {
        guard let due = r.dueDay else { return .undated }
        if r.isOverdue(now: now, timeZone: timeZone) { return .overdue }
        switch Day(now, timeZone: timeZone).days(until: due) {
        case ...0: return .today
        case 1: return .tomorrow
        case 2...7: return .week
        default: return .later
        }
    }

    public static func sorted(_ list: [Reminder], by sort: Sort) -> [Reminder] {
        func dueKey(_ r: Reminder) -> Int {
            guard let d = r.dueDay else { return .max }
            return d.number * 1440 + (r.dueTime?.minutes ?? 1439)
        }
        return list.sorted { a, b in
            switch sort {
            case .due: return (dueKey(a), -a.priority.rawValue, a.title) < (dueKey(b), -b.priority.rawValue, b.title)
            case .priority: return (-a.priority.rawValue, dueKey(a), a.title) < (-b.priority.rawValue, dueKey(b), b.title)
            case .title: return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
            case .created: return a.createdAt > b.createdAt
            }
        }
    }

    public static func matches(_ r: Reminder, query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return true }
        let fields = [r.title, r.details, r.notes] + r.tags + r.subtasks.map(\.title)
        return fields.contains { $0.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}
