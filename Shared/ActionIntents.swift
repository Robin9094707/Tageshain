import AlarmKit
import AppIntents
import Foundation
import TageshainCore

/// Befehle aus Widgets, Live Activities und Systemalarmen.
enum IntentCommand: Hashable, Sendable {
    case alarmStopped(UUID)
    case openWakeTask(UUID)
    case pauseTimer(UUID), resumeTimer(UUID), stopTimer(UUID)
    case completeReminder(UUID)
    case toggleShoppingItem(UUID)
    case confirmCommitment(UUID)
    case sessionPauseResume(UUID), sessionNext(UUID)
    case open(QuickAction), startTimer(minutes: Int), setAlarm(UUID, isOn: Bool)
}

/// `LiveActivityIntent`s laufen im App-Prozess. Die App setzt dort beim Start den Empfänger;
/// im Widget-Prozess ist er leer und wird nie aufgerufen.
@MainActor
enum IntentBridge {
    static var handler: ((IntentCommand) async -> Void)?

    static func send(_ command: IntentCommand?) async {
        if let command { await handler?(command) }
    }
}

struct AlarmStoppedIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Wecker beenden"
    static let isDiscoverable = false
    @Parameter(title: "Kennung") var sourceID: String
    init() {}
    init(sourceID: String) { self.sourceID = sourceID }
    func perform() async throws -> some IntentResult {
        await IntentBridge.send(UUID(uuidString: sourceID).map(IntentCommand.alarmStopped))
        return .result()
    }
}

struct OpenWakeTaskIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Aufwachaufgabe öffnen"
    static let isDiscoverable = false
    static let openAppWhenRun = true
    @Parameter(title: "Kennung") var sourceID: String
    init() {}
    init(sourceID: String) { self.sourceID = sourceID }
    func perform() async throws -> some IntentResult {
        await IntentBridge.send(UUID(uuidString: sourceID).map(IntentCommand.openWakeTask))
        return .result()
    }
}

struct TimerControlIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Timer steuern"
    static let isDiscoverable = false
    @Parameter(title: "Kennung") var sourceID: String
    @Parameter(title: "Aktion") var action: String
    init() {}
    init(sourceID: String, action: String) {
        self.sourceID = sourceID
        self.action = action
    }
    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: sourceID) {
            switch action {
            case "pause": await IntentBridge.send(.pauseTimer(id))
            case "resume": await IntentBridge.send(.resumeTimer(id))
            default: await IntentBridge.send(.stopTimer(id))
            }
        }
        return .result()
    }
}

struct SessionControlIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Ablauf steuern"
    static let isDiscoverable = false
    @Parameter(title: "Kennung") var sourceID: String
    @Parameter(title: "Aktion") var action: String
    init() {}
    init(sourceID: String, action: String) {
        self.sourceID = sourceID
        self.action = action
    }
    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: sourceID) {
            await IntentBridge.send(action == "next" ? .sessionNext(id) : .sessionPauseResume(id))
        }
        return .result()
    }
}

struct CompleteReminderWidgetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Aufgabe erledigen"
    static let isDiscoverable = false
    @Parameter(title: "Kennung") var sourceID: String
    init() {}
    init(sourceID: String) { self.sourceID = sourceID }
    func perform() async throws -> some IntentResult {
        await IntentBridge.send(UUID(uuidString: sourceID).map(IntentCommand.completeReminder))
        return .result()
    }
}

struct ConfirmCommitmentWidgetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Vorhaben bestätigen"
    static let isDiscoverable = false
    @Parameter(title: "Kennung") var sourceID: String
    init() {}
    init(sourceID: String) { self.sourceID = sourceID }
    func perform() async throws -> some IntentResult {
        await IntentBridge.send(UUID(uuidString: sourceID).map(IntentCommand.confirmCommitment))
        return .result()
    }
}

struct ToggleShoppingItemWidgetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Artikel abhaken"
    static let isDiscoverable = false
    @Parameter(title: "Kennung") var sourceID: String
    init() {}
    init(sourceID: String) { self.sourceID = sourceID }
    func perform() async throws -> some IntentResult {
        await IntentBridge.send(UUID(uuidString: sourceID).map(IntentCommand.toggleShoppingItem))
        return .result()
    }
}
