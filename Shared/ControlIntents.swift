import AppIntents
import Foundation
import TageshainCore

// Diese Absichten liegen in App und Widget-Erweiterung: iOS zeigt sie im Kontrollzentrum an und führt sie in der App aus.

/// Auswahl für das Kontrollzentrum. Therapie fehlt hier bewusst.
enum ControlAction: String, AppEnum {
    case reminder, alarm, timer, event, shopping, routine, breathing, commitment, countdown, planner, grove
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Aktion"
    static let caseDisplayRepresentations: [ControlAction: DisplayRepresentation] = [
        .reminder: DisplayRepresentation(title: "Neue Erinnerung", image: .init(systemName: "checklist")),
        .alarm: DisplayRepresentation(title: "Neuer Wecker", image: .init(systemName: "alarm")),
        .timer: DisplayRepresentation(title: "Neuer Timer", image: .init(systemName: "timer")),
        .event: DisplayRepresentation(title: "Neuer Termin", image: .init(systemName: "calendar.badge.plus")),
        .shopping: DisplayRepresentation(title: "Einkauf ergänzen", image: .init(systemName: "cart.badge.plus")),
        .routine: DisplayRepresentation(title: "Neue Routine", image: .init(systemName: "sparkles")),
        .breathing: DisplayRepresentation(title: "Atempause", image: .init(systemName: "wind")),
        .commitment: DisplayRepresentation(title: "Neues Vorhaben", image: .init(systemName: "checkmark.seal")),
        .countdown: DisplayRepresentation(title: "Neue Vorfreude", image: .init(systemName: "gift")),
        .planner: DisplayRepresentation(title: "Zeitleiste", image: .init(systemName: "calendar.day.timeline.left")),
        .grove: DisplayRepresentation(title: "Mein Hain", image: .init(systemName: "tree"))
    ]
    var action: QuickAction { QuickAction(rawValue: rawValue) ?? .reminder }
    var title: String {
        switch self {
        case .reminder: "Neue Erinnerung"
        case .alarm: "Neuer Wecker"
        case .timer: "Neuer Timer"
        case .event: "Neuer Termin"
        case .shopping: "Einkauf ergänzen"
        case .routine: "Neue Routine"
        case .breathing: "Atempause"
        case .commitment: "Neues Vorhaben"
        case .countdown: "Neue Vorfreude"
        case .planner: "Zeitleiste"
        case .grove: "Mein Hain"
        }
    }
}

struct OpenActionIntent: AppIntent {
    static let title: LocalizedStringResource = "In Tageshain öffnen"
    static let isDiscoverable = false
    static let openAppWhenRun = true
    @Parameter(title: "Aktion") var action: ControlAction
    init() {}
    init(_ action: ControlAction) { self.action = action }
    func perform() async throws -> some IntentResult {
        await IntentBridge.send(.open(action.action))
        return .result()
    }
}

struct StartTimerControlIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Timer sofort starten"
    static let isDiscoverable = false
    @Parameter(title: "Minuten") var minutes: Int
    init() {}
    init(minutes: Int) { self.minutes = minutes }
    func perform() async throws -> some IntentResult {
        await IntentBridge.send(.startTimer(minutes: minutes))
        return .result()
    }
}

struct ToggleAlarmIntent: SetValueIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Wecker ein- oder ausschalten"
    static let isDiscoverable = false
    @Parameter(title: "Kennung") var sourceID: String
    @Parameter(title: "Eingeschaltet") var value: Bool
    init() {}
    init(sourceID: String) { self.sourceID = sourceID }
    func perform() async throws -> some IntentResult {
        let isOn = value
        await IntentBridge.send(UUID(uuidString: sourceID).map { .setAlarm($0, isOn: isOn) })
        return .result()
    }
}
