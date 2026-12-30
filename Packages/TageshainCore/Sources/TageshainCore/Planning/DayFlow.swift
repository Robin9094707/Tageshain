import Foundation

/// Der heutige Tag als kurze Zeitleiste für die Startseite: was offen blieb, was gerade läuft, was kommt und wo Luft ist.
public struct DayFlow: Hashable, Sendable {
    public enum Phase: Hashable, Sendable { case late, current, upcoming }
    public enum Row: Hashable, Identifiable, Sendable {
        case item(TimelineItem, Phase)
        case now
        case gap(from: Int, minutes: Int)
        public var id: String {
            switch self {
            case .item(let item, _): item.id
            case .now: "now"
            case .gap(let from, let minutes): "gap-\(from + minutes)"
            }
        }
    }

    public var allDay: [TimelineItem]
    /// Vorbei oder erledigt.
    public var past: [TimelineItem]
    public var rows: [Row]
    /// Weitere Einträge, die nicht mehr in `rows` passen.
    public var more: Int
    /// Ein Eintrag, der nur auf einer eigenen Karte steht, belegt gerade die Zeit bis dahin.
    public var busyUntil: Int?
    /// Beginn des nächsten Eintrags, auch wenn er nur auf einer eigenen Karte steht.
    public var nextStart: Int?

    /// `elsewhere` sind Einträge, die nur auf einer eigenen Karte stehen. Sie erscheinen hier nicht, ihre Zeit gilt aber nie als frei.
    public init(items: [TimelineItem], elsewhere: [TimelineItem] = [], now: Int, limit: Int = 6, minimumGap: Int = 30) {
        allDay = items.filter { $0.start == nil }
        let timed = items.filter { $0.start != nil }.sorted { ($0.start!, $0.title, $0.id) < ($1.start!, $1.title, $1.id) }
        var past: [TimelineItem] = [], late: [TimelineItem] = [], current: [TimelineItem] = [], upcoming: [TimelineItem] = []
        for item in timed {
            let start = item.start!
            if item.isDone { past.append(item) } else if start > now || (start == now && item.minutes == 0) { upcoming.append(item) } else if item.end > now { current.append(item) } else if item.source == .reminder || item.source == .commitment {
                // Offene Aufgaben verschwinden nicht, nur weil ihre Uhrzeit vorbei ist.
                late.append(item)
            } else { past.append(item) }
        }
        self.past = past
        rows = late.map { .item($0, .late) } + current.map { .item($0, .current) }
        if current.isEmpty { rows.append(.now) }
        let busy = elsewhere.filter { !$0.isDone && $0.start != nil && $0.minutes > 0 && $0.end > now }.map { (start: $0.start!, end: $0.end) }.sorted { $0.start < $1.start }
        busyUntil = busy.filter { $0.start <= now }.map(\.end).max()
        nextStart = (upcoming.compactMap(\.start) + busy.map(\.start).filter { $0 > now }).min()
        var free = max(now, current.map(\.end).max() ?? now)
        for item in upcoming.prefix(max(1, limit)) {
            let start = item.start!
            // Von mehreren freien Stücken bis zum nächsten Eintrag zählt das längste.
            var best = (from: free, minutes: 0)
            for hidden in busy + [(start: start, end: start)] where hidden.start <= start {
                if hidden.start - free > best.minutes { best = (free, hidden.start - free) }
                free = max(free, hidden.end)
            }
            if best.minutes >= minimumGap { rows.append(.gap(from: best.from, minutes: best.minutes)) }
            rows.append(.item(item, .upcoming))
            free = max(free, item.end)
        }
        more = max(0, upcoming.count - max(1, limit))
    }

    /// Anteil, der von einem laufenden Eintrag schon vergangen ist.
    public static func progress(_ item: TimelineItem, now: Int) -> Double {
        guard let start = item.start, item.minutes > 0 else { return 0 }
        return min(max(Double(now - start) / Double(item.minutes), 0), 1)
    }
}
