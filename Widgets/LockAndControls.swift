import AppIntents
import SwiftUI
import TageshainCore
import WidgetKit

// MARK: Sperrbildschirm

enum LockChoice: String, AppEnum {
    case dayClock, day, event, tasks, alarm, commitments, countdown, shopping, grove, date
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Inhalt"
    static let caseDisplayRepresentations: [LockChoice: DisplayRepresentation] = [
        .dayClock: DisplayRepresentation(title: "Tagesuhr", subtitle: "Dein Tag als Ring oder Band", image: .init(systemName: "sun.max.fill")),
        .day: DisplayRepresentation(title: "Mein Tag", subtitle: "Fortschritt deiner Aufgaben", image: .init(systemName: "leaf.fill")),
        .event: DisplayRepresentation(title: "Nächster Termin", image: .init(systemName: "calendar")),
        .tasks: DisplayRepresentation(title: "Offene Aufgaben", image: .init(systemName: "checklist")),
        .alarm: DisplayRepresentation(title: "Nächster Wecker", image: .init(systemName: "alarm.fill")),
        .commitments: DisplayRepresentation(title: "Dranbleiben", image: .init(systemName: "checkmark.seal.fill")),
        .countdown: DisplayRepresentation(title: "Vorfreude", image: .init(systemName: "gift.fill")),
        .shopping: DisplayRepresentation(title: "Einkaufsliste", image: .init(systemName: "cart.fill")),
        .grove: DisplayRepresentation(title: "Mein Hain", image: .init(systemName: "tree.fill")),
        .date: DisplayRepresentation(title: "Datum", image: .init(systemName: "calendar.circle"))
    ]
}

struct ChooseLockIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Inhalt wählen"
    static let description = IntentDescription("Bestimmt, was auf dem Sperrbildschirm steht.")
    @Parameter(title: "Inhalt", default: .dayClock) var choice: LockChoice
}

struct LockEntry: TimelineEntry {
    let date: Date
    let snapshot: SharedSnapshot
    let choice: LockChoice
}

struct LockProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> LockEntry { LockEntry(date: .now, snapshot: SharedSnapshot(), choice: .dayClock) }
    func snapshot(for configuration: ChooseLockIntent, in context: Context) async -> LockEntry { LockEntry(date: .now, snapshot: .load(), choice: configuration.choice) }
    func timeline(for configuration: ChooseLockIntent, in context: Context) async -> Timeline<LockEntry> {
        let s = SharedSnapshot.load()
        let changes = (s.events + s.alarms).compactMap(\.date).filter { $0 < Day(.now).adding(1).date() }.sorted()
        return Timeline(entries: FaceTimes.dates(from: .now, hours: 24, extra: changes).map { LockEntry(date: $0, snapshot: s, choice: configuration.choice) }, policy: .atEnd)
    }
}

struct LockScreenWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "lock", intent: ChooseLockIntent.self, provider: LockProvider()) { entry in LockWidgetView(entry: entry) }
            .configurationDisplayName("Sperrbildschirm").description("Tagesuhr, Aufgaben, Wecker und mehr. Antippen, um den Inhalt zu wählen.")
            .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

extension WidgetFamily {
    /// Form auf dem Sperrbildschirm, sonst `nil`.
    var lockShape: LockShape? {
        switch self {
        case .accessoryCircular: .circular
        case .accessoryRectangular: .rectangular
        case .accessoryInline: .inline
        default: nil
        }
    }
}

private struct LockWidgetView: View {
    let entry: LockEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        let content = LockContent(rawValue: entry.choice.rawValue) ?? .dayClock
        LockFace(content: content, snapshot: entry.snapshot, date: entry.date, shape: family.lockShape ?? .circular)
            .containerBackground(.clear, for: .widget)
            .widgetURL(URL(string: "tageshain://\(content.link)"))
            .environment(\.locale, Locale(identifier: "de_DE"))
    }
}

// MARK: Kontrollzentrum

struct ChooseActionIntent: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Aktion wählen"
    @Parameter(title: "Aktion", default: .reminder) var action: ControlAction
}

struct ActionControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "control.action", intent: ChooseActionIntent.self) { configuration in
            ControlWidgetButton(action: OpenActionIntent(configuration.action)) {
                Label { Text(verbatim: configuration.action.title) } icon: { Image(systemName: configuration.action.action.symbol) }
            }
        }
        .displayName("Schnellaktion").description("Öffnet Tageshain genau dort, wo du willst.")
        .promptsForUserConfiguration()
    }
}

struct ChooseMinutesIntent: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Dauer wählen"
    @Parameter(title: "Minuten", default: 10, inclusiveRange: (1, 600)) var minutes: Int
}

struct TimerControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "control.timer", intent: ChooseMinutesIntent.self) { configuration in
            ControlWidgetButton(action: StartTimerControlIntent(minutes: configuration.minutes)) {
                Label("Timer \(configuration.minutes) Min.", systemImage: "timer")
            }
        }
        .displayName("Timer starten").description("Startet sofort einen Timer mit deiner Lieblingsdauer.")
        .promptsForUserConfiguration()
    }
}

struct AlarmEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Wecker"
    static let defaultQuery = AlarmQuery()
    let id: UUID
    let name: String
    let time: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(time) \(name)", image: .init(systemName: "alarm.fill")) }
}

struct AlarmQuery: EntityQuery {
    private var all: [AlarmEntity] { SharedSnapshot.load().alarmStates.map { AlarmEntity(id: $0.id, name: $0.name, time: $0.time.text) } }
    func entities(for identifiers: [UUID]) async throws -> [AlarmEntity] { all.filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> [AlarmEntity] { all }
}

struct ChooseAlarmIntent: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Wecker wählen"
    @Parameter(title: "Wecker") var alarm: AlarmEntity?
}

struct AlarmControl: ControlWidget {
    struct Provider: AppIntentControlValueProvider {
        func previewValue(configuration: ChooseAlarmIntent) -> SharedSnapshot.AlarmState? { nil }
        func currentValue(configuration: ChooseAlarmIntent) async throws -> SharedSnapshot.AlarmState? {
            let states = SharedSnapshot.load().alarmStates
            return configuration.alarm.map { chosen in states.first { $0.id == chosen.id } } ?? states.first
        }
    }

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "control.alarm", provider: Provider()) { state in
            ControlWidgetToggle(isOn: state?.isOn ?? false, action: ToggleAlarmIntent(sourceID: state?.id.uuidString ?? "")) {
                Text(verbatim: state?.name ?? "Wecker")
            } valueLabel: { isOn in
                Label { Text(verbatim: isOn ? state?.time.text ?? "Ein" : "Aus") } icon: { Image(systemName: isOn ? "alarm.fill" : "alarm") }
            }
        }
        .displayName("Wecker ein/aus").description("Schaltet einen deiner Wecker, ohne die App zu öffnen.")
        .promptsForUserConfiguration()
    }
}

struct BreathingControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "control.breathing") {
            ControlWidgetButton(action: OpenActionIntent(.breathing)) { Label("Atempause", systemImage: "wind") }
        }.displayName("Atempause").description("Ein Moment zum Durchatmen.")
    }
}

struct LockAndControlsBundle: WidgetBundle {
    var body: some Widget {
        LockScreenWidget()
        ActionControl()
        TimerControl()
        AlarmControl()
        BreathingControl()
    }
}
