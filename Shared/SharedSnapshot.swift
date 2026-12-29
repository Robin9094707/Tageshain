import Foundation
import SwiftUI
import TageshainCore

/// Minimaler Ausschnitt für Widgets. Enthält niemals Therapie-, Stimmungs- oder Standortdaten.
struct SharedSnapshot: Codable, Hashable {
    struct Item: Codable, Hashable, Identifiable {
        var id: UUID
        var title: String
        var date: Date?
        var symbol: String
        var colorHex: String
        var isAllDay = false
    }
    struct RoutineState: Codable, Hashable {
        var name: String
        var symbol: String
        var done: Int
        var total: Int
    }

    var updatedAt = Date(timeIntervalSince1970: 0)
    var accentHex = "#3E7D5A"
    var openToday: [Item] = []
    var openTodayCount = 0
    var doneToday = 0
    var upcomingReminders: [Item] = []
    var events: [Item] = []
    var alarms: [Item] = []
    var shoppingName = ""
    var shoppingDone = 0
    var shoppingTotal = 0
    var shoppingOpen: [Item] = []
    var routine: RoutineState?
    var vacationTitle: String?
    var vacationStart: Date?
    var vacationEnd: Date?

    static let groupID = "group.de.rj.tageshain"

    static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?.appending(path: "widget-snapshot.json")
    }

    static func load() -> SharedSnapshot {
        guard let url, let data = try? Data(contentsOf: url),
              let value = try? TolerantCodec.decode(SharedSnapshot.self, from: data, prototype: SharedSnapshot()) else { return SharedSnapshot() }
        return value
    }

    /// Gibt `true` zurück, wenn sich der sichtbare Inhalt geändert hat.
    func write() -> Bool {
        guard let url = Self.url else { return false }
        var old = Self.load()
        old.updatedAt = updatedAt
        guard old != self, let data = try? TolerantCodec.encode(self) else { return false }
        return (try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil
    }
}

extension Color {
    init(hex: String) {
        var value: UInt64 = 0
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard digits.count == 6, Scanner(string: digits).scanHexInt64(&value) else {
            self = .gray
            return
        }
        self.init(.sRGB, red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }
}

