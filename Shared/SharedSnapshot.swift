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

    struct CommitmentState: Codable, Hashable, Identifiable {
        var id: UUID
        var title: String
        var symbol: String
        var colorHex: String
        var time: TimeOfDay
        var isDone: Bool
        /// Bestätigung nur in der App möglich.
        var needsApp: Bool
    }
    /// Wecker zum Schalten im Kontrollzentrum.
    struct AlarmState: Codable, Hashable, Identifiable {
        var id: UUID
        var name: String
        var time: TimeOfDay
        var isOn: Bool
    }
    /// Plan eines Tages für Widgets, ohne Therapie.
    struct DayPlan: Codable, Hashable {
        struct Entry: Codable, Hashable, Identifiable {
            var id: String
            var title: String
            var symbol: String
            var colorHex: String
            var start: Int?
            var minutes: Int
            var isDone: Bool
        }
        var day: Day
        var entries: [Entry]
        var commitments: [CommitmentState]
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
    var plans: [DayPlan] = []
    var countdowns: [Countdown] = []
    var designs: [WidgetDesign] = []
    var groveStart: Day?
    var groveCounts: [Int] = []
    var alarmStates: [AlarmState] = []

    func plan(on day: Day) -> DayPlan? { plans.first { $0.day == day } }
    func commitments(on day: Day) -> [CommitmentState] { plan(on: day)?.commitments ?? [] }
    func grove(on day: Day) -> [Int] { groveStart == day.startOfWeek && groveCounts.count == 7 ? groveCounts : Array(repeating: 0, count: 7) }
    /// Gewählter Countdown, sonst der nächste.
    func countdown(_ id: UUID?, at date: Date) -> Countdown? {
        let today = Day(date)
        if let id, let found = countdowns.first(where: { $0.id == id }) { return found }
        return countdowns.filter { $0.next(from: today) != nil }.min { $0.next(from: today)! < $1.next(from: today)! }
    }

    // MARK: Bilder für Widgets

    static var photoFolder: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?.appending(path: "widget-photos", directoryHint: .isDirectory) }
    static func photo(_ id: UUID?) -> UIImage? {
        guard let id, let url = photoFolder?.appending(path: "\(id.uuidString).jpg") else { return nil }
        return UIImage(contentsOfFile: url.path(percentEncoded: false))
    }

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

