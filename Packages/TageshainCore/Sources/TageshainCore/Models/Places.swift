import Foundation

public struct Place: Record {
    public static let kind = RecordKind.place
    public var id = UUID()
    public var name = "Zuhause"
    public var symbol = "house.fill"
    public var latitude = 0.0
    public var longitude = 0.0
    public var radius = 150.0
    public init() {}
    public var isValid: Bool {
        (-90...90).contains(latitude) && (-180...180).contains(longitude) && !(latitude == 0 && longitude == 0)
    }
}

public struct LocationRule: Record {
    public static let kind = RecordKind.locationRule
    public enum Event: String, Codable, CaseIterable, Sendable {
        case enter, exit
        public var title: String { self == .enter ? "Bei Ankunft" : "Beim Verlassen" }
    }

    public var id = UUID()
    public var placeID = UUID()
    public var event: Event = .enter
    public var message = ""
    public var isEnabled = true
    public var repeats = true
    public var usesTimeWindow = false
    public var windowStart = TimeOfDay(8)
    public var windowEnd = TimeOfDay(20)
    public var weekdays: Set<Int> = Set(1...7)
    public var minimumIntervalMinutes = 15
    public var priority: Priority = .medium
    public var shoppingListID: UUID?
    public var reminderID: UUID?
    public var lastTriggered: Date?
    public init() {}

    /// Ohne Filter genügt ein Systemauslöser (Standortzugriff „Beim Verwenden“).
    /// Mit Filtern muss Tageshain das Ereignis im Hintergrund selbst prüfen („Immer“).
    public var needsBackgroundEvaluation: Bool {
        usesTimeWindow || weekdays != Set(1...7) || minimumIntervalMinutes > 0 && repeats
    }

    public func shouldTrigger(event: Event, now: Date, timeZone: TimeZone = .current) -> Bool {
        guard isEnabled, event == self.event else { return false }
        if !repeats, lastTriggered != nil { return false }
        if let last = lastTriggered, now.timeIntervalSince(last) < Double(max(minimumIntervalMinutes, 1)) * 60 { return false }
        let time = TimeOfDay(now, timeZone: timeZone)
        var weekday = Day(now, timeZone: timeZone).weekday
        if usesTimeWindow {
            if windowStart <= windowEnd {
                guard time >= windowStart, time <= windowEnd else { return false }
            } else {
                // Fenster über Mitternacht: Die frühen Stunden gehören zum Vortag.
                guard time >= windowStart || time <= windowEnd else { return false }
                if time <= windowEnd { weekday = weekday == 1 ? 7 : weekday - 1 }
            }
        }
        return weekdays.contains(weekday)
    }
}

public enum RegionPriority {
    /// iOS überwacht höchstens 20 Regionen je App.
    public static let systemLimit = 20

    /// Wählt die tatsächlich überwachten Regeln: Priorität, danach Entfernung, danach Name.
    public static func select(_ rules: [LocationRule], places: [Place], near: (lat: Double, lon: Double)? = nil,
                              limit: Int = systemLimit) -> [LocationRule] {
        let byID = Dictionary(places.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func distance(_ rule: LocationRule) -> Double {
            guard let near, let p = byID[rule.placeID] else { return 0 }
            let dLat = p.latitude - near.lat
            let dLon = (p.longitude - near.lon) * cos(near.lat * .pi / 180)
            return (dLat * dLat + dLon * dLon).squareRoot()
        }
        let candidates = rules.filter { $0.isEnabled && byID[$0.placeID]?.isValid == true && ($0.repeats || $0.lastTriggered == nil) }
        return Array(candidates.sorted {
            ($0.priority.rawValue, -distance($0), $1.id.uuidString) > ($1.priority.rawValue, -distance($1), $0.id.uuidString)
        }.prefix(limit))
    }
}
