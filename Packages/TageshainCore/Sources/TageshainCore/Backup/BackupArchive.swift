import Foundation

public struct StoredItem: Codable, Hashable, Sendable {
    public var kind: String
    public var id: UUID
    /// Unveränderter JSON-Inhalt des Datensatzes.
    public var payload: Data
    public init(kind: String, id: UUID, payload: Data) {
        self.kind = kind
        self.id = id
        self.payload = payload
    }
}

/// Lesbares, versioniertes Sicherungsformat.
public enum BackupArchive {
    public static let formatVersion = 1
    static let identifier = "tageshain-backup"

    public enum Failure: Error, Equatable {
        case notABackup, newerVersion(Int), damaged
        public var message: String {
            switch self {
            case .notABackup: "Diese Datei ist keine Tageshain-Sicherung."
            case .newerVersion: "Diese Sicherung stammt aus einer neueren App-Version. Bitte aktualisiere Tageshain zuerst."
            case .damaged: "Die Sicherung ist beschädigt. Es wurde nichts verändert."
            }
        }
    }

    public static func encode(_ items: [StoredItem], appVersion: String, now: Date) throws -> Data {
        let records: [[String: Any]] = try items.map {
            ["kind": $0.kind, "id": $0.id.uuidString, "data": try JSONSerialization.jsonObject(with: $0.payload)]
        }
        let root: [String: Any] = ["format": identifier, "version": formatVersion, "appVersion": appVersion,
                                   "createdAt": ISO8601DateFormatter().string(from: now), "records": records]
        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }

    public static func decode(_ data: Data) throws -> [StoredItem] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["format"] as? String == identifier else { throw Failure.notABackup }
        guard let version = root["version"] as? Int else { throw Failure.damaged }
        guard version <= formatVersion else { throw Failure.newerVersion(version) }
        guard let records = root["records"] as? [[String: Any]] else { throw Failure.damaged }
        return try records.map { r in
            guard let kind = r["kind"] as? String, let text = r["id"] as? String, let id = UUID(uuidString: text),
                  let content = r["data"] as? [String: Any] else { throw Failure.damaged }
            let payload = try JSONSerialization.data(withJSONObject: content, options: [.sortedKeys])
            guard validate(kind: kind, payload: payload) else { throw Failure.damaged }
            return StoredItem(kind: kind, id: id, payload: payload)
        }
    }

    /// Prüft, ob ein Datensatz bekannter Art lesbar ist. Unbekannte Arten bleiben unangetastet erhalten.
    static func validate(kind: String, payload: Data) -> Bool {
        guard let known = RecordKind(rawValue: kind) else { return true }
        func ok<T: Record>(_ type: T.Type) -> Bool { (try? TolerantCodec.decode(type, from: payload)) != nil }
        switch known {
        case .settings: return ok(AppSettings.self)
        case .category: return ok(ItemCategory.self)
        case .reminder: return ok(Reminder.self)
        case .alarm: return ok(AlarmDefinition.self)
        case .timer: return ok(TimerItem.self)
        case .event: return ok(PlannerEvent.self)
        case .dayTemplate: return ok(DayTemplate.self)
        case .routine: return ok(Routine.self)
        case .routineLog: return ok(RoutineLog.self)
        case .therapySession: return ok(TherapySession.self)
        case .therapyTemplate: return ok(TherapyTemplate.self)
        case .moodEntry: return ok(MoodEntry.self)
        case .shoppingList: return ok(ShoppingList.self)
        case .vacation: return ok(Vacation.self)
        case .place: return ok(Place.self)
        case .locationRule: return ok(LocationRule.self)
        case .alarmHistory: return ok(AlarmHistoryEntry.self)
        case .countdown: return ok(Countdown.self)
        case .commitment: return ok(Commitment.self)
        case .photo: return ok(StoredPhoto.self)
        case .widgetDesign: return ok(WidgetDesign.self)
        case .departure: return ok(Departure.self)
        case .lastTime: return ok(LastTime.self)
        case .storedThing: return ok(StoredThing.self)
        case .levelReading: return ok(LevelReading.self)
        case .counter: return ok(TallyCounter.self)
        }
    }

    public struct Preview: Hashable, Sendable {
        public var new: [String: Int] = [:]
        public var conflicting: [String: Int] = [:]
        public var identical = 0
        public var newCount: Int { new.values.reduce(0, +) }
        public var conflictCount: Int { conflicting.values.reduce(0, +) }
    }

    public static func preview(_ incoming: [StoredItem], existing: [StoredItem]) -> Preview {
        let current = Dictionary(existing.map { ($0.id, $0.payload) }, uniquingKeysWith: { a, _ in a })
        var p = Preview()
        for item in incoming {
            guard let old = current[item.id] else {
                p.new[item.kind, default: 0] += 1
                continue
            }
            let same = (try? JSONSerialization.jsonObject(with: old) as? NSDictionary) == (try? JSONSerialization.jsonObject(with: item.payload) as? NSDictionary)
            if same { p.identical += 1 } else { p.conflicting[item.kind, default: 0] += 1 }
        }
        return p
    }
}
