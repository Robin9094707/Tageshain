import Foundation

public struct TherapySegment: Codable, Hashable, Identifiable, Sendable {
    public enum Signal: String, Codable, CaseIterable, Sendable {
        case none, haptic, quiet, notification, alarm
        public var title: String {
            switch self {
            case .none: "Kein Signal"
            case .haptic: "Haptisch (App geöffnet)"
            case .quiet: "Lautlose Mitteilung"
            case .notification: "Mitteilung mit Ton"
            case .alarm: "Lauter Wecker"
            }
        }
    }

    public var id = UUID()
    public var name = "Abschnitt"
    public var minutes = 10
    public var colorHex = "#3E7D5A"
    public var symbol = "circle.fill"
    public var notes = ""
    public var signal: Signal = .none

    public init(name: String = "Abschnitt", minutes: Int = 10, colorHex: String = "#3E7D5A", symbol: String = "circle.fill") {
        self.name = name
        self.minutes = minutes
        self.colorHex = colorHex
        self.symbol = symbol
    }
}

public struct TherapyTask: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var title = ""
    public var isDone = false
    public init(title: String) { self.title = title }
}

public struct TherapySession: Record {
    public static let kind = RecordKind.therapySession
    public enum Place: String, Codable, CaseIterable, Sendable {
        case practice, home, online, other
        public var title: String {
            switch self {
            case .practice: "Einrichtung"
            case .home: "Zuhause"
            case .online: "Online"
            case .other: "Sonstiger Ort"
            }
        }
    }

    public var id = UUID()
    public var title = "Therapie"
    public var day = Day(2026, 1, 1)
    public var start = TimeOfDay(17)
    public var durationMinutes = 60
    public var recurrence = RecurrenceRule()
    public var therapist = ""
    public var facility = ""
    public var place: Place = .practice
    public var placeName = ""
    public var address = ""
    public var notes = ""
    public var preparation = ""
    public var topics = ""
    public var goals = ""
    public var followUp = ""
    public var tasks: [TherapyTask] = []
    public var leadMinutes: [Int] = []
    public var segments: [TherapySegment] = []
    public var run: TherapyRun?
    public init() {}

    public var endMinutes: Int { start.minutes + durationMinutes }
    public var timeText: String { "\(start.text)–\(TimeOfDay(minutes: endMinutes % 1440).text)" }

    public func nextDay(from: Day, calendar: WorkCalendar) -> Day? {
        recurrence.repeats ? recurrence.next(from: from, start: day, calendar: calendar) : (day >= from ? day : nil)
    }

    public func occurs(on date: Day, calendar: WorkCalendar) -> Bool {
        recurrence.repeats ? recurrence.occurs(on: date, start: day, calendar: calendar) : day == date
    }
}

public struct TherapyTemplate: Record {
    public static let kind = RecordKind.therapyTemplate
    public var id = UUID()
    public var name = "Vorlage"
    public var durationMinutes = 60
    public var segments: [TherapySegment] = []
    public init() {}
    public init(name: String, durationMinutes: Int, segments: [TherapySegment]) {
        self.name = name
        self.durationMinutes = durationMinutes
        self.segments = segments
    }
}

public struct MoodEntry: Record {
    public static let kind = RecordKind.moodEntry
    public var id = UUID()
    public var day = Day(2026, 1, 1)
    /// 1…5, reine Selbsteinschätzung ohne Bewertung durch die App.
    public var level = 3
    public var text = ""
    public init() {}
}

public enum TherapyLayout {
    public static let palette = ["#3E7D5A", "#3B6FB5", "#C07A2C", "#7A5BB0", "#C4506A", "#2F8F9D", "#8A6A4F", "#6B7F2A"]

    public static func total(_ s: [TherapySegment]) -> Int { s.reduce(0) { $0 + max(0, $1.minutes) } }
    /// Positiv = freie Zeit, negativ = überbucht.
    public static func free(_ s: [TherapySegment], duration: Int) -> Int { duration - total(s) }

    /// Start- und Endminute je Abschnitt relativ zum Beginn.
    public static func offsets(_ s: [TherapySegment]) -> [(start: Int, end: Int)] {
        var cursor = 0
        return s.map { segment in
            let start = cursor
            cursor += max(0, segment.minutes)
            return (start, cursor)
        }
    }

    /// Verteilt die Gesamtdauer im bisherigen Verhältnis; jeder Abschnitt behält mindestens eine Minute.
    public static func distributed(_ s: [TherapySegment], duration: Int, evenly: Bool = false) -> [TherapySegment] {
        guard !s.isEmpty, duration >= s.count else { return s }
        let weights = s.map { evenly ? 1.0 : Double(max(1, $0.minutes)) }
        let sum = weights.reduce(0, +)
        let exact = weights.map { Double(duration) * $0 / sum }
        var minutes = exact.map { max(1, Int($0)) }
        // Rest zuerst an die größten Nachkommastellen; Mindestminuten gehen zulasten der längsten Abschnitte.
        let order = exact.indices.sorted { (exact[$0] - Double(minutes[$0]), -$0) > (exact[$1] - Double(minutes[$1]), -$1) }
        var rest = duration - minutes.reduce(0, +)
        for i in order where rest > 0 {
            minutes[i] += 1
            rest -= 1
        }
        while rest < 0, let i = minutes.indices.max(by: { minutes[$0] < minutes[$1] }) {
            minutes[i] -= 1
            rest += 1
        }
        return zip(s, minutes).map { segment, value in
            var copy = segment
            copy.minutes = value
            return copy
        }
    }

    /// Überträgt eine Einteilung auf eine andere Gesamtdauer. Verhältnis und Anteil freier Zeit bleiben gleich.
    public static func fitted(_ s: [TherapySegment], from old: Int, to new: Int) -> [TherapySegment] {
        guard old != new, old > 0, !s.isEmpty else { return s }
        let target = free(s, duration: old) == 0 ? new : Int((Double(total(s) * new) / Double(old)).rounded())
        return distributed(s, duration: max(s.count, target))
    }

    /// Gleiche Einteilung, unabhängig von den internen IDs.
    public static func isSamePlan(_ a: [TherapySegment], _ b: [TherapySegment]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { x, y in var y = y; y.id = x.id; return x == y }
    }

    /// Verschiebt die Grenze hinter Abschnitt `index`. Der Nachbar gleicht aus; am Ende ändert sich nur die Dauer.
    public static func movingBoundary(_ s: [TherapySegment], after index: Int, to minute: Int, duration: Int) -> [TherapySegment] {
        guard s.indices.contains(index) else { return s }
        var result = s
        let start = offsets(s)[index].start
        if s.indices.contains(index + 1) {
            let end = offsets(s)[index + 1].end
            let boundary = min(max(minute, start + 1), max(start + 1, end - 1))
            result[index].minutes = boundary - start
            result[index + 1].minutes = max(1, end - boundary)
        } else {
            result[index].minutes = min(max(minute, start + 1), max(duration, start + 1)) - start
        }
        return result
    }

    public static let examples: [TherapyTemplate] = [
        .init(name: "60 Minuten", durationMinutes: 60, segments: [
            .init(name: "Ankommen", minutes: 10, colorHex: palette[0], symbol: "leaf.fill"),
            .init(name: "Gespräch", minutes: 40, colorHex: palette[1], symbol: "bubble.left.and.bubble.right.fill"),
            .init(name: "Abschluss", minutes: 10, colorHex: palette[2], symbol: "checkmark.circle.fill")]),
        .init(name: "120 Minuten mit Pause", durationMinutes: 120, segments: [
            .init(name: "Ankommen", minutes: 15, colorHex: palette[0], symbol: "leaf.fill"),
            .init(name: "Aktuelle Themen", minutes: 30, colorHex: palette[1], symbol: "text.bubble.fill"),
            .init(name: "Pause", minutes: 15, colorHex: palette[6], symbol: "cup.and.saucer.fill"),
            .init(name: "Hauptgespräch", minutes: 45, colorHex: palette[3], symbol: "bubble.left.and.bubble.right.fill"),
            .init(name: "Abschluss", minutes: 15, colorHex: palette[2], symbol: "checkmark.circle.fill")])
    ]
}

/// Laufende Therapiestunde. Alle Werte beruhen auf absoluten Zeitpunkten und überstehen Neustarts.
public struct TherapyRun: Codable, Hashable, Sendable {
    public var segments: [TherapySegment]
    /// Tatsächliche Länge je Abschnitt in Sekunden (durch Verlängern, Kürzen, Überspringen veränderlich).
    public var lengths: [TimeInterval]
    /// Beginn der Zeitachse, um Pausen verschoben.
    public var origin: Date
    public var pausedAt: Date?

    public struct Position: Hashable, Sendable {
        public let index: Int
        public let segmentElapsed: TimeInterval
        public let segmentRemaining: TimeInterval
        public let totalElapsed: TimeInterval
        public let totalRemaining: TimeInterval
    }

    /// Nicht verplante Zeit wird als eigener Abschnitt „Freie Zeit“ angehängt.
    public init?(segments: [TherapySegment], duration: Int, now: Date) {
        var list = segments.filter { $0.minutes > 0 }
        let free = TherapyLayout.free(list, duration: duration)
        if free > 0 { list.append(TherapySegment(name: list.isEmpty ? "Therapiestunde" : "Freie Zeit", minutes: free, colorHex: "#8E9A92", symbol: "circle.dotted")) }
        guard !list.isEmpty else { return nil }
        self.segments = list
        lengths = list.map { Double($0.minutes) * 60 }
        origin = now
    }

    public var total: TimeInterval { lengths.reduce(0, +) }
    public func elapsed(now: Date) -> TimeInterval { min(total, max(0, (pausedAt ?? now).timeIntervalSince(origin))) }
    public func isFinished(now: Date) -> Bool { elapsed(now: now) >= total }

    public func position(now: Date) -> Position {
        let all = elapsed(now: now)
        var start = 0.0
        for (i, length) in lengths.enumerated() {
            if all < start + length || i == lengths.count - 1 {
                let done = min(all - start, length)
                return Position(index: i, segmentElapsed: done, segmentRemaining: length - done,
                                totalElapsed: all, totalRemaining: total - all)
            }
            start += length
        }
        return Position(index: 0, segmentElapsed: 0, segmentRemaining: 0, totalElapsed: all, totalRemaining: 0)
    }

    /// Voraussichtliches Ende; während einer Pause wandert es mit.
    public func endDate(now: Date) -> Date { now.addingTimeInterval(position(now: now).totalRemaining) }

    /// Zukünftige Abschnittsenden (leer, solange pausiert ist).
    public func upcomingBoundaries(now: Date) -> [(index: Int, date: Date)] {
        guard pausedAt == nil else { return [] }
        var end = origin
        var result: [(Int, Date)] = []
        for (i, length) in lengths.enumerated() {
            end = end.addingTimeInterval(length)
            if end > now, length > 0 { result.append((i, end)) }
        }
        return result
    }

    public mutating func pause(now: Date) { if pausedAt == nil, !isFinished(now: now) { pausedAt = now } }

    public mutating func resume(now: Date) {
        guard let paused = pausedAt else { return }
        origin = origin.addingTimeInterval(now.timeIntervalSince(paused))
        pausedAt = nil
    }

    /// Beendet den aktuellen Abschnitt sofort; die restliche Zeit entfällt.
    public mutating func skip(now: Date) {
        let p = position(now: now)
        guard p.index < lengths.count - 1 else { return }
        lengths[p.index] = p.segmentElapsed
    }

    /// Springt an den Anfang des vorherigen Abschnitts (volle geplante Dauer).
    public mutating func back(now: Date) {
        let p = position(now: now)
        let target = max(0, p.index - 1)
        for i in target...p.index { lengths[i] = Double(segments[i].minutes) * 60 }
        origin = (pausedAt ?? now).addingTimeInterval(-lengths.prefix(target).reduce(0, +))
    }

    /// Verlängert (positiv) oder verkürzt (negativ) den aktuellen Abschnitt; nie unter die bereits vergangene Zeit.
    public mutating func adjust(minutes: Int, now: Date) {
        let p = position(now: now)
        lengths[p.index] = max(p.segmentElapsed + 1, lengths[p.index] + Double(minutes) * 60)
    }
}
