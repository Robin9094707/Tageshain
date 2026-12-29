import Foundation
import SwiftData
import TageshainCore

/// Schema Version 1. Dieses Schema darf nach der ersten Veröffentlichung nicht mehr verändert werden;
/// neue Felder gehören in die JSON-Inhalte oder in ein neues `SchemaV2` mit Migrationsstufe.
enum SchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [StoredRecord.self] }

    @Model
    final class StoredRecord {
        @Attribute(.unique) var recordID: UUID
        var kind: String
        /// Versioniertes, fehlertolerantes JSON (siehe `TolerantCodec`).
        var payload: Data
        var updatedAt: Date

        init(recordID: UUID, kind: String, payload: Data, updatedAt: Date) {
            self.recordID = recordID
            self.kind = kind
            self.payload = payload
            self.updatedAt = updatedAt
        }
    }
}

typealias StoredRecord = SchemaV1.StoredRecord

enum TageshainMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    /// Neue Stufen werden hier angehängt, bestehende niemals verändert.
    static var stages: [MigrationStage] { [] }
}

/// Einziger Zugang zur Datenbank.
@MainActor
final class RecordStore {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private var rows: [UUID: StoredRecord] = [:]
    /// Nicht lesbare Datensätze: werden nie gelöscht und sind exportierbar.
    private(set) var unreadable: [StoredItem] = []

    static var directory: URL { URL.applicationSupportDirectory.appending(path: "Tageshain", directoryHint: .isDirectory) }
    static var fileURL: URL { directory.appending(path: "Tageshain.store") }

    init(url: URL?) throws {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let configuration: ModelConfiguration
        if let url {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                    attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
            configuration = ModelConfiguration("Tageshain", schema: schema, url: url, cloudKitDatabase: .none)
        } else {
            configuration = ModelConfiguration("Tageshain", schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        }
        container = try ModelContainer(for: schema, migrationPlan: TageshainMigrationPlan.self, configurations: [configuration])
        container.mainContext.autosaveEnabled = false
        for row in try container.mainContext.fetch(FetchDescriptor<StoredRecord>()) { rows[row.recordID] = row }
    }

    func load<T: Record>(_ type: T.Type) -> [T] {
        rows.values.filter { $0.kind == T.kind.rawValue }.compactMap { row in
            do { return try TolerantCodec.decode(type, from: row.payload) } catch {
                unreadable.append(StoredItem(kind: row.kind, id: row.recordID, payload: row.payload))
                return nil
            }
        }
    }

    func save<T: Record>(_ values: [T]) throws {
        for value in values { put(StoredItem(kind: T.kind.rawValue, id: value.id, payload: try TolerantCodec.encode(value))) }
        try commit()
    }

    func delete(_ ids: [UUID]) throws {
        for id in ids {
            if let row = rows.removeValue(forKey: id) { context.delete(row) }
        }
        try commit()
    }

    /// Rohdaten für Sicherungen; enthält auch unbekannte und unlesbare Datensätze.
    func allItems() -> [StoredItem] {
        rows.values.map { StoredItem(kind: $0.kind, id: $0.recordID, payload: $0.payload) }.sorted { $0.id.uuidString < $1.id.uuidString }
    }

    func restore(_ items: [StoredItem], replacingExisting: Bool) throws {
        for item in items where replacingExisting || rows[item.id] == nil { put(item) }
        try commit()
        unreadable = []
    }

    func deleteEverything() throws {
        rows.values.forEach(context.delete)
        rows = [:]
        unreadable = []
        try commit()
    }

    private func put(_ item: StoredItem) {
        if let row = rows[item.id] {
            row.payload = item.payload
            row.kind = item.kind
            row.updatedAt = .now
        } else {
            let row = StoredRecord(recordID: item.id, kind: item.kind, payload: item.payload, updatedAt: .now)
            context.insert(row)
            rows[item.id] = row
        }
    }

    private func commit() throws {
        do { try context.save() } catch {
            // Speicherzustand und Datenbank wieder in Einklang bringen, ohne Daten zu verwerfen.
            context.rollback()
            rows = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<StoredRecord>()).map { ($0.recordID, $0) })
            throw error
        }
    }

    static func setExcludedFromBackup(_ excluded: Bool) {
        var url = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = excluded
        try? url.setResourceValues(values)
    }
}
