import AppIntents
import Foundation
import TageshainCore

enum SiriFailure: Error, CustomLocalizedStringResourceConvertible {
    case disabled, unavailable, invalid
    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .disabled: "Siri und Kurzbefehle sind in Tageshain ausgeschaltet."
        case .unavailable: "Bitte öffne Tageshain zuerst einmal."
        case .invalid: "Diese Angabe ist nicht möglich."
        }
    }
}

@MainActor
private func siriModel() throws -> AppModel {
    guard let model = Bootstrap.shared.model else { throw SiriFailure.unavailable }
    guard model.settings.siriEnabled else { throw SiriFailure.disabled }
    return model
}

struct ReminderEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Erinnerung"
    static let defaultQuery = ReminderQuery()
    let id: UUID
    let title: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }
}

struct ReminderQuery: EntityStringQuery {
    @MainActor func entities(for identifiers: [UUID]) async throws -> [ReminderEntity] { try siriModel().reminders.filter { identifiers.contains($0.id) }.map { ReminderEntity(id: $0.id, title: $0.title) } }
    @MainActor func entities(matching string: String) async throws -> [ReminderEntity] { try siriModel().openReminders.filter { ReminderGrouping.matches($0, query: string) }.map { ReminderEntity(id: $0.id, title: $0.title) } }
    @MainActor func suggestedEntities() async throws -> [ReminderEntity] { try ReminderGrouping.sorted(siriModel().openReminders, by: .due).prefix(20).map { ReminderEntity(id: $0.id, title: $0.title) } }
}

struct RoutineEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Routine"
    static let defaultQuery = RoutineQuery()
    let id: UUID
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct RoutineQuery: EntityQuery {
    @MainActor func entities(for identifiers: [UUID]) async throws -> [RoutineEntity] { try siriModel().routines.filter { identifiers.contains($0.id) }.map { RoutineEntity(id: $0.id, name: $0.name) } }
    @MainActor func suggestedEntities() async throws -> [RoutineEntity] { try siriModel().routines.map { RoutineEntity(id: $0.id, name: $0.name) } }
}

struct CreateReminderIntent: AppIntent {
    static let title: LocalizedStringResource = "Erinnerung erstellen"
    @Parameter(title: "Titel", requestValueDialog: "Woran möchtest du erinnert werden?") var name: String
    @Parameter(title: "Zeitpunkt") var date: Date?
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = try siriModel()
        var r = Reminder(title: name, dueDay: date.map { Day($0) }, dueTime: date.map { TimeOfDay($0) })
        r.createdAt = .now
        r.updatedAt = .now
        model.save(r)
        await model.syncNow()
        return .result(dialog: "Erinnerung erstellt.")
    }
}

struct CompleteReminderIntent: AppIntent {
    static let title: LocalizedStringResource = "Erinnerung erledigen"
    @Parameter(title: "Erinnerung") var reminder: ReminderEntity
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = try siriModel()
        guard let r = model.reminders.first(where: { $0.id == reminder.id && $0.isActive }) else { throw SiriFailure.invalid }
        model.complete(r)
        await model.syncNow()
        return .result(dialog: "Erledigt.")
    }
}

struct CreateAlarmIntent: AppIntent {
    static let title: LocalizedStringResource = "Wecker stellen"
    @Parameter(title: "Uhrzeit", kind: .time, requestValueDialog: "Um wie viel Uhr?") var time: Date
    @Parameter(title: "Name", default: "Wecker") var name: String
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = try siriModel()
        var a = AlarmDefinition(name: name, time: TimeOfDay(time))
        a.onceDay = AlarmPlanner.resolvedOnceDay(time: a.time, now: .now)
        a.isTemporary = true
        model.save(a)
        await model.syncNow()
        return model.alarmService.authorization == .authorized ? .result(dialog: "Wecker gestellt für \(a.time.text) Uhr.") : .result(dialog: "Der Wecker ist gespeichert. Öffne Tageshain und erlaube Wecker, damit er klingelt.")
    }
}

struct StartTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Timer starten"
    @Parameter(title: "Minuten", inclusiveRange: (1, 1439), requestValueDialog: "Wie viele Minuten?") var minutes: Int
    @Parameter(title: "Name", default: "Timer") var name: String
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = try siriModel()
        model.startTimer(TimerItem(name: name, duration: Double(minutes) * 60))
        await model.syncNow()
        return .result(dialog: "Timer über \(minutes) Minuten gestartet.")
    }
}

struct StopTimersIntent: AppIntent {
    static let title: LocalizedStringResource = "Timer beenden"
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = try siriModel()
        let active = model.timers.filter { $0.phase == .running || $0.phase == .paused }
        active.forEach(model.resetTimer)
        return .result(dialog: active.isEmpty ? "Es läuft kein Timer." : "Timer beendet.")
    }
}

struct AddShoppingIntent: AppIntent {
    static let title: LocalizedStringResource = "Zur Einkaufsliste hinzufügen"
    @Parameter(title: "Artikel", requestValueDialog: "Was möchtest du hinzufügen?") var text: String
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = try siriModel()
        let items = ShoppingParser.parse(text)
        guard !items.isEmpty else { throw SiriFailure.invalid }
        model.addShopping(items)
        await model.syncNow()
        return .result(dialog: "Auf der Einkaufsliste.")
    }
}

struct ShowDayIntent: AppIntent {
    static let title: LocalizedStringResource = "Tagesplan anzeigen"
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        // Enthält bewusst keine Therapietermine.
        .result(dialog: "\(AssistantService.answer(.today, model: try siriModel()))")
    }
}

struct StartRoutineIntent: AppIntent {
    static let title: LocalizedStringResource = "Routine starten"
    static let openAppWhenRun = true
    @Parameter(title: "Routine") var routine: RoutineEntity
    @MainActor func perform() async throws -> some IntentResult {
        let model = try siriModel()
        model.startRoutine(routine.id)
        model.router.sheet = .runRoutine(routine.id)
        return .result()
    }
}

struct OpenAlarmsIntent: AppIntent {
    static let title: LocalizedStringResource = "Weckerübersicht öffnen"
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { try siriModel().router.tab = .alarms; return .result() }
}

struct OpenTherapyIntent: AppIntent {
    static let title: LocalizedStringResource = "Therapieplanung öffnen"
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult {
        let model = try siriModel()
        guard model.settings.therapyEnabled else { throw SiriFailure.invalid }
        model.router.tab = .more
        return .result()
    }
}

struct TageshainShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: CreateReminderIntent(), phrases: ["Erstelle in \(.applicationName) eine Erinnerung", "Neue Erinnerung in \(.applicationName)"], shortTitle: "Erinnerung", systemImageName: "checklist")
        AppShortcut(intent: CreateAlarmIntent(), phrases: ["Stelle in \(.applicationName) einen Wecker"], shortTitle: "Wecker", systemImageName: "alarm")
        AppShortcut(intent: StartTimerIntent(), phrases: ["Starte einen Timer in \(.applicationName)", "Starte einen \(.applicationName) Timer"], shortTitle: "Timer", systemImageName: "timer")
        AppShortcut(intent: AddShoppingIntent(), phrases: ["Füge etwas zu meiner \(.applicationName) Einkaufsliste hinzu"], shortTitle: "Einkauf", systemImageName: "cart")
        AppShortcut(intent: ShowDayIntent(), phrases: ["Was steht heute in \(.applicationName) an", "Zeige meinen \(.applicationName) Tag"], shortTitle: "Mein Tag", systemImageName: "leaf")
        AppShortcut(intent: StartRoutineIntent(), phrases: ["Starte eine Routine in \(.applicationName)"], shortTitle: "Routine", systemImageName: "sparkles")
    }
}
