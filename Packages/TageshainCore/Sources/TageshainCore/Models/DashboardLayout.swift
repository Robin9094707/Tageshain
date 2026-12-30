import Foundation

/// Schnellaktionen der Startseite und des Kontrollzentrums.
public enum QuickAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case reminder, alarm, timer, event, shopping, routine, breathing, commitment, countdown, therapy, planner, grove, assistant, departure, lastTime, storedThing
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .reminder: "Erinnerung"
        case .alarm: "Wecker"
        case .timer: "Timer"
        case .event: "Termin"
        case .shopping: "Einkauf"
        case .routine: "Routine"
        case .breathing: "Atempause"
        case .commitment: "Vorhaben"
        case .countdown: "Vorfreude"
        case .therapy: "Therapie"
        case .planner: "Zeitleiste"
        case .grove: "Mein Hain"
        case .assistant: "Assistent"
        case .departure: "Losgehen"
        case .lastTime: "Zuletzt gemacht"
        case .storedThing: "Wo liegt’s?"
        }
    }
    public var symbol: String {
        switch self {
        case .reminder: "checklist"
        case .alarm: "alarm"
        case .timer: "timer"
        case .event: "calendar.badge.plus"
        case .shopping: "cart.badge.plus"
        case .routine: "sparkles"
        case .breathing: "wind"
        case .commitment: "checkmark.seal"
        case .countdown: "gift"
        case .therapy: "person.2"
        case .planner: "calendar.day.timeline.left"
        case .grove: "tree"
        case .assistant: "wand.and.stars"
        case .departure: "figure.walk"
        case .lastTime: "arrow.trianglehead.counterclockwise"
        case .storedThing: "shippingbox"
        }
    }
    /// Legt etwas Neues an; sonst öffnet die Aktion nur einen Bereich.
    public var adds: Bool { ![.breathing, .planner, .grove, .assistant].contains(self) }
    public static let standard: [QuickAction] = [.reminder, .alarm, .timer, .event, .shopping, .routine, .breathing, .commitment, .countdown, .therapy]
}

public enum DashboardLayout {
    /// Karten in Zeilen: Zwei aufeinanderfolgende halbe Karten teilen sich eine Zeile.
    public static func rows(_ cards: [DashboardCard], compact: [DashboardCard]) -> [[DashboardCard]] {
        var rows: [[DashboardCard]] = []
        for card in cards {
            if compact.contains(card), let last = rows.last, last.count == 1, compact.contains(last[0]) { rows[rows.count - 1].append(card) } else { rows.append([card]) }
        }
        return rows
    }

    /// Was eine eigene Karte hat, lässt die Zeitleiste der Startseite weg. So steht nichts doppelt da.
    public static func sourcesWithOwnCard(_ visible: [DashboardCard]) -> Set<TimelineItem.Source> {
        let owners: [DashboardCard: TimelineItem.Source] = [.nextAlarm: .alarm, .routines: .routine, .commitments: .commitment, .departure: .departure, .therapy: .therapy]
        return Set(visible.compactMap { owners[$0] })
    }

    /// Verschiebt eine Karte um einen Platz unter den gerade sichtbaren Karten.
    public static func moved(_ card: DashboardCard, by step: Int, in cards: [DashboardCard], visible: [DashboardCard]) -> [DashboardCard] {
        guard let i = visible.firstIndex(of: card), visible.indices.contains(i + step),
              let from = cards.firstIndex(of: card), let to = cards.firstIndex(of: visible[i + step]) else { return cards }
        var result = cards
        result.remove(at: from)
        result.insert(card, at: to)
        return result
    }
}
