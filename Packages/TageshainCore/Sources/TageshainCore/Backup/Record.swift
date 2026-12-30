import Foundation

/// Art eines gespeicherten Datensatzes. Rohwerte sind Teil des Speicherformats
/// und dürfen niemals umbenannt werden.
public enum RecordKind: String, Codable, CaseIterable, Sendable {
    case settings, category, reminder, alarm, timer, event, dayTemplate, routine, routineLog
    case therapySession, therapyTemplate, moodEntry, shoppingList, vacation, place, locationRule, alarmHistory, countdown, commitment, photo, widgetDesign, departure, lastTime, storedThing, levelReading, counter
}

/// Jeder speicherbare Typ besitzt eine stabile ID und einen Prototyp mit Standardwerten.
///
/// Regel: Optionale Eigenschaften müssen im Prototyp `nil` sein, sonst würden
/// gelöschte Werte beim Laden wieder auftauchen (durch Test abgesichert).
public protocol Record: Codable, Identifiable, Hashable, Sendable where ID == UUID {
    static var kind: RecordKind { get }
    var id: UUID { get set }
    init()
}

/// Migrationssicheres JSON-Format: Fehlende Felder werden beim Laden mit den
/// Standardwerten des Prototyps aufgefüllt. So bleiben alte Daten nach Updates lesbar.
public enum TolerantCodec {
    public static func encoder(pretty: Bool = false) -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        e.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
        return e
    }

    public static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return d
    }

    public static func encode<T: Encodable>(_ value: T) throws -> Data { try encoder().encode(value) }

    public static func decode<T: Codable>(_ type: T.Type, from data: Data, prototype: T) throws -> T {
        if let direct = try? decoder().decode(type, from: data) { return direct }
        let base = try JSONSerialization.jsonObject(with: encode(prototype))
        let stored = try JSONSerialization.jsonObject(with: data)
        let merged = try JSONSerialization.data(withJSONObject: merge(base: base, stored: stored))
        return try decoder().decode(type, from: merged)
    }

    public static func decode<T: Record>(_ type: T.Type, from data: Data) throws -> T {
        try decode(type, from: data, prototype: T())
    }

    static func merge(base: Any, stored: Any) -> Any {
        guard var result = base as? [String: Any], let update = stored as? [String: Any] else { return stored }
        for (key, value) in update {
            if let old = result[key] { result[key] = merge(base: old, stored: value) } else { result[key] = value }
        }
        return result
    }
}
