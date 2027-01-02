import Foundation
import Observation
import SwiftUI
import TageshainCore
import UIKit

/// Verbindet einen Datensatztyp mit seiner Sammlung im `AppModel`.
protocol StoredCollection: Record {
    @MainActor static var path: ReferenceWritableKeyPath<AppModel, [Self]> { get }
}

extension ItemCategory: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [ItemCategory]> { \.categories } }
extension Reminder: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [Reminder]> { \.reminders } }
extension AlarmDefinition: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [AlarmDefinition]> { \.alarms } }
extension AlarmHistoryEntry: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [AlarmHistoryEntry]> { \.alarmHistory } }
extension TimerItem: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [TimerItem]> { \.timers } }
extension PlannerEvent: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [PlannerEvent]> { \.events } }
extension DayTemplate: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [DayTemplate]> { \.dayTemplates } }
extension Routine: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [Routine]> { \.routines } }
extension RoutineLog: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [RoutineLog]> { \.routineLogs } }
extension TherapySession: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [TherapySession]> { \.sessions } }
extension TherapyTemplate: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [TherapyTemplate]> { \.therapyTemplates } }
extension MoodEntry: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [MoodEntry]> { \.moods } }
extension ShoppingList: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [ShoppingList]> { \.shoppingLists } }
extension Vacation: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [Vacation]> { \.vacations } }
extension Place: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [Place]> { \.places } }
extension LocationRule: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [LocationRule]> { \.locationRules } }
extension Commitment: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [Commitment]> { \.commitments } }
extension StoredPhoto: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [StoredPhoto]> { \.photos } }
extension WidgetDesign: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [WidgetDesign]> { \.designs } }
extension Departure: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [Departure]> { \.departures } }
extension LastTime: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [LastTime]> { \.lastTimes } }
extension StoredThing: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [StoredThing]> { \.things } }
extension LevelReading: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [LevelReading]> { \.levelReadings } }
extension TallyCounter: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [TallyCounter]> { \.counters } }
extension Countdown: StoredCollection { @MainActor static var path: ReferenceWritableKeyPath<AppModel, [Countdown]> { \.countdowns } }

/// Zentraler Zustand der App. Oberflächen lesen hier und ändern Daten ausschließlich über
/// `save`/`delete`; danach werden alle Systemdienste gemeinsam abgeglichen.
@MainActor
@Observable
final class AppModel {
    var categories: [ItemCategory] = []
    var reminders: [Reminder] = []
    var alarms: [AlarmDefinition] = []
    var alarmHistory: [AlarmHistoryEntry] = []
    var timers: [TimerItem] = []
    var events: [PlannerEvent] = []
    var dayTemplates: [DayTemplate] = []
    var routines: [Routine] = []
    var routineLogs: [RoutineLog] = []
    var sessions: [TherapySession] = []
    var therapyTemplates: [TherapyTemplate] = []
    var moods: [MoodEntry] = []
    var shoppingLists: [ShoppingList] = []
    var vacations: [Vacation] = []
    var places: [Place] = []
    var locationRules: [LocationRule] = []
    var countdowns: [Countdown] = []
    var commitments: [Commitment] = []
    var photos: [StoredPhoto] = []
    var designs: [WidgetDesign] = []
    var departures: [Departure] = []
    var lastTimes: [LastTime] = []
    var things: [StoredThing] = []
    var levelReadings: [LevelReading] = []
    var counters: [TallyCounter] = []
    private(set) var settings = AppSettings()

    let router = Router()
    let alarmService = AlarmService()
    let notifications = NotificationService()
    let location = LocationService()
    let tips = TipStore()
    let lock = PrivacyLock()

    /// Verständliche Meldung nach einem Fehler; wird als Hinweis angezeigt.
    var alertMessage: String?
    /// Zählt hoch, wenn alle Tagesaufgaben erledigt wurden (dezente Blätteranimation).
    var celebration = 0

    @ObservationIgnored private(set) var store: RecordStore
    @ObservationIgnored private var syncTask: Task<Void, Never>?
    @ObservationIgnored var lastSnapshotDay: Day?

    init(store: RecordStore) {
        self.store = store
        reload()
        location.onEvent = { [weak self] placeID, event in self?.handleLocation(placeID: placeID, event: event) }
        location.onStatusChange = { [weak self] in self?.scheduleSync() }
        notifications.onAction = { [weak self] action in await self?.handle(action) }
        notifications.configure()
        lock.isUnlocked = !settings.locksApp
    }

    var workCalendar: WorkCalendar { WorkCalendar(settings: settings.work, vacations: vacations) }
    var today: Day { Day(.now) }

    // MARK: Laden und Speichern

    func reload() {
        let storedSettings = store.load(AppSettings.self).first
        settings = storedSettings ?? AppSettings()
        categories = store.load(ItemCategory.self).sorted { $0.order < $1.order }
        if storedSettings == nil, categories.isEmpty {
            categories = ItemCategory.defaults
            persist { try store.save(categories) }
        }
        reminders = store.load(Reminder.self)
        alarms = store.load(AlarmDefinition.self).sorted { ($0.time, $0.name) < ($1.time, $1.name) }
        alarmHistory = store.load(AlarmHistoryEntry.self).sorted { $0.firedAt > $1.firedAt }
        timers = store.load(TimerItem.self).sorted { $0.name < $1.name }
        events = store.load(PlannerEvent.self)
        dayTemplates = store.load(DayTemplate.self).sorted { $0.name < $1.name }
        routines = store.load(Routine.self).sorted { ($0.time?.minutes ?? 9999, $0.name) < ($1.time?.minutes ?? 9999, $1.name) }
        routineLogs = store.load(RoutineLog.self)
        sessions = store.load(TherapySession.self)
        therapyTemplates = store.load(TherapyTemplate.self).sorted { $0.name < $1.name }
        moods = store.load(MoodEntry.self).sorted { $0.day > $1.day }
        shoppingLists = store.load(ShoppingList.self).sorted { $0.createdAt < $1.createdAt }
        vacations = store.load(Vacation.self).sorted { $0.startDay < $1.startDay }
        places = store.load(Place.self).sorted { $0.name < $1.name }
        locationRules = store.load(LocationRule.self)
        countdowns = store.load(Countdown.self)
        commitments = store.load(Commitment.self).sorted { ($0.time, $0.title) < ($1.time, $1.title) }
        photos = store.load(StoredPhoto.self)
        designs = store.load(WidgetDesign.self).sorted { $0.name < $1.name }
        departures = store.load(Departure.self)
        lastTimes = store.load(LastTime.self)
        things = store.load(StoredThing.self)
        levelReadings = store.load(LevelReading.self)
        counters = store.load(TallyCounter.self)
        Haptics.appearance = settings.appearance
        if storedSettings == nil {
            settings.adoptNewStandards(isNew: true)
        } else if settings.dashboardRevision < AppSettings.currentDashboard || settings.appearanceRevision < 1 {
            updateSettings { $0.adoptNewStandards(isNew: false) }
        }
    }

    @discardableResult
    private func persist(_ work: () throws -> Void) -> Bool {
        do {
            try work()
            return true
        } catch {
            alertMessage = "Die Änderung konnte nicht gespeichert werden. Deine bisherigen Daten sind unverändert."
            return false
        }
    }

    func save<T: StoredCollection>(_ value: T) { save([value]) }

    func save<T: StoredCollection>(_ values: [T]) {
        guard !values.isEmpty, persist({ try store.save(values) }) else { return }
        for value in values {
            if let i = self[keyPath: T.path].firstIndex(where: { $0.id == value.id }) {
                self[keyPath: T.path][i] = value
            } else {
                self[keyPath: T.path].append(value)
            }
        }
        scheduleSync()
    }

    func delete<T: StoredCollection>(_ value: T) { delete([value]) }

    func delete<T: StoredCollection>(_ values: [T]) {
        let ids = Set(values.map(\.id))
        guard !ids.isEmpty, persist({ try store.delete(Array(ids)) }) else { return }
        self[keyPath: T.path].removeAll { ids.contains($0.id) }
        scheduleSync()
    }

    func updateSettings(_ change: (inout AppSettings) -> Void) {
        var copy = settings
        change(&copy)
        guard copy != settings, persist({ try store.save([copy]) }) else { return }
        settings = copy
        Haptics.appearance = copy.appearance
        scheduleSync()
    }

    /// Bindung für Einstellungsseiten.
    func binding<V>(_ path: WritableKeyPath<AppSettings, V>) -> Binding<V> {
        Binding(get: { self.settings[keyPath: path] }, set: { value in self.updateSettings { $0[keyPath: path] = value } })
    }

    func replaceStoreContent(_ items: [StoredItem], replacingExisting: Bool) throws {
        try store.restore(items, replacingExisting: replacingExisting)
        reload()
        scheduleSync()
    }

    func deleteAllData() async {
        guard persist({ try store.deleteEverything() }) else { return }
        await SessionActivityService.endAll()
        reload()
        SpotlightService.removeAll()
        await syncNow()
    }

    // MARK: Abgleich mit iOS

    /// Bündelt schnelle Änderungen zu einem Abgleich.
    func scheduleSync() {
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await self?.syncNow()
        }
    }

    func syncNow() async {
        settle(now: .now)
        await alarmService.sync(alarms: alarms, timers: timers, sessions: settings.therapyEnabled ? sessions : [],
                                calendar: workCalendar, discreetTherapy: settings.discreetTherapy)
        let monitored = location.sync(rules: locationRules, places: places)
        await notifications.sync(input: notificationInput, calendar: workCalendar, locationRules: monitored, places: places,
                                 badge: settings.showsBadge ? dueTodayReminders.count : 0)
        writeSnapshot()
        SpotlightService.sync(self)
    }

    private var notificationInput: NotificationInput {
        var input = NotificationInput()
        input.reminders = reminders
        input.events = settings.householdEnabled ? events : events.filter { $0.style != .household }
        input.routines = routines
        input.therapy = settings.therapyEnabled ? sessions : []
        input.commitments = commitments
        input.countdowns = countdowns
        input.departures = departures
        input.timers = timers.filter { $0.phase == .running && !alarmService.covers($0) }
        input.preferences = settings.notificationPreferences
        input.discreetTherapy = settings.discreetTherapy
        input.allDayTime = settings.allDayTime
        return input
    }

    /// Räumt abgelaufene Zustände auf: einmalige Wecker, Timer, Therapiestunden.
    private func settle(now: Date) {
        let calendar = workCalendar
        var changed: [AlarmDefinition] = []
        for alarm in alarms {
            switch AlarmPlanner.aftermath(alarm, now: now, calendar: calendar) {
            case .none: continue
            case .disable:
                var copy = alarm
                copy.isEnabled = false
                changed.append(copy)
            case .remove:
                if settings.keepsAlarmHistory {
                    var entry = AlarmHistoryEntry()
                    entry.name = alarm.name
                    entry.firedAt = (alarm.onceDay ?? today).date(at: alarm.time)
                    if persist({ try store.save([entry]) }) { alarmHistory.insert(entry, at: 0) }
                }
                if persist({ try store.delete([alarm.id]) }) { alarms.removeAll { $0.id == alarm.id } }
            }
        }
        if !changed.isEmpty, persist({ try store.save(changed) }) {
            for c in changed { if let i = alarms.firstIndex(where: { $0.id == c.id }) { alarms[i] = c } }
        }
        for index in timers.indices {
            var timer = timers[index]
            guard timer.settle(now: now) else { continue }
            if timer.repeats { timer.start(now: now) }
            if persist({ try store.save([timer]) }) { timers[index] = timer }
        }
        let trashLimit = now.addingTimeInterval(-30 * 86_400)
        let expired = reminders.filter { ($0.trashedAt ?? .distantFuture) < trashLimit }.map(\.id)
        if !expired.isEmpty, persist({ try store.delete(expired) }) { reminders.removeAll { expired.contains($0.id) } }
    }

    func appBecameActive() async {
        notifications.clearDelivered()
        await alarmService.refreshAuthorization()
        await notifications.refreshStatus()
        location.refreshStatus()
        await syncNow()
        await SessionActivityService.refresh(self)
    }

    // MARK: Abfragen

    var openReminders: [Reminder] { reminders.filter(\.isActive) }
    var dueTodayReminders: [Reminder] {
        let now = Date.now
        return openReminders.filter { [.overdue, .today].contains(ReminderGrouping.section($0, now: now)) }
    }
    var completedTodayCount: Int {
        let day = today
        return reminders.filter { $0.trashedAt == nil && $0.completedAt.map { Day($0) } == day }.count
    }

    func events(on day: Day) -> [PlannerEvent] {
        let visible = settings.householdEnabled ? events : events.filter { $0.style != .household }
        return PlannerLogic.events(on: day, in: visible, calendar: workCalendar)
    }

    func nextAlarm(now: Date = .now) -> (alarm: AlarmDefinition, date: Date)? {
        let calendar = workCalendar
        return alarms.compactMap { a in AlarmPlanner.nextFire(a, after: now, calendar: calendar).map { (a, $0.date) } }.min { $0.1 < $1.1 }
    }

    func nextTherapy(from day: Day? = nil) -> (session: TherapySession, day: Day)? {
        let now = Date.now
        let calendar = workCalendar
        return sessions.compactMap { s -> (TherapySession, Day)? in
            var from = day ?? today
            if from == today, s.occurs(on: from, calendar: calendar),
               from.date(at: s.start).addingTimeInterval(Double(s.durationMinutes) * 60) < now { from = from.adding(1) }
            return s.nextDay(from: from, calendar: calendar).map { (s, $0) }
        }.min { ($0.1, $0.0.start) < ($1.1, $1.0.start) }
    }

    func category(_ id: UUID?) -> ItemCategory? { id.flatMap { id in categories.first { $0.id == id } } }
    func color(for reminder: Reminder) -> Color { Color(hex: reminder.colorHex ?? category(reminder.categoryID)?.colorHex ?? settings.appearance.accentHex) }
    func color(for event: PlannerEvent) -> Color { Color(hex: event.colorHex ?? category(event.categoryID)?.colorHex ?? settings.appearance.accentHex) }
}

/// Navigation und von außen angeforderte Ziele.
@MainActor
@Observable
final class Router {
    enum Tab: String, CaseIterable, Hashable {
        case today, planner, alarms, lists, more
        var title: String {
            switch self {
            case .today: "Heute"
            case .planner: "Planung"
            case .alarms: "Wecker"
            case .lists: "Listen"
            case .more: "Mehr"
            }
        }
        var symbol: String {
            switch self {
            case .today: "leaf.fill"
            case .planner: "calendar"
            case .alarms: "alarm.fill"
            case .lists: "checklist"
            case .more: "ellipsis.circle.fill"
            }
        }
    }

    enum Sheet: Identifiable, Hashable {
        case reminder(Reminder), event(PlannerEvent), alarm(AlarmDefinition), timer, shopping(UUID?), routine(Routine)
        case therapy(TherapySession), assistant, runRoutine(UUID)
        case countdown(Countdown), breathing, grove, commitment(Commitment), design(WidgetDesign)
        case shoppingList(ShoppingList), departure(Departure), runDeparture(UUID), lastTime(LastTime), storedThing(StoredThing), evening
        var id: String {
            switch self {
            case .reminder(let r): "reminder-\(r.id)"
            case .event(let e): "event-\(e.id)"
            case .alarm(let a): "alarm-\(a.id)"
            case .timer: "timer"
            case .shopping(let id): "shopping-\(id?.uuidString ?? "")"
            case .routine(let r): "routine-\(r.id)"
            case .therapy(let t): "therapy-\(t.id)"
            case .assistant: "assistant"
            case .countdown(let c): "countdown-\(c.id)"
            case .breathing: "breathing"
            case .commitment(let c): "commitment-\(c.id)"
            case .design(let d): "design-\(d.id)"
            case .grove: "grove"
            case .shoppingList(let l): "shoppingList-\(l.id)"
            case .departure(let d): "departure-\(d.id)"
            case .runDeparture(let id): "runDeparture-\(id)"
            case .lastTime(let t): "lastTime-\(t.id)"
            case .storedThing(let t): "thing-\(t.id)"
            case .evening: "evening"
            case .runRoutine(let id): "run-\(id)"
            }
        }
    }

    var tab: Tab = .today { didSet { if tab != oldValue { arrive() } } }
    /// Zählt jedes Ankommen in einem Bereich; Inhalte blenden sich dann sanft ein.
    private(set) var arrivals = 0
    @ObservationIgnored private(set) var arrivedAt = Date.distantPast
    func arrive() {
        arrivedAt = .now
        arrivals += 1
    }
    /// Stelle, an die die Zeitleiste der Planung springen soll.
    struct TimelineJump: Hashable { var day: Day; var minute: Int }
    var timelineJump: TimelineJump?
    /// Führt von überall an dieselbe Stelle der großen Zeitleiste.
    func openTimeline(on day: Day, minute: Int) {
        plannerDay = day
        timelineJump = TimelineJump(day: day, minute: min(max(minute, 0), 1435))
        tab = .planner
    }
    /// Gesicherte Messung, gegen die die Wasserwaage gerade vergleicht.
    var levelReference: LevelReading?
    /// Das zentrale Plus ist aufgeklappt.
    var isAdding = false
    var alarmSection = 0
    var listSection = 0
    var plannerDay = Day(.now)
    var sheet: Sheet?
    /// Vorschau nach dem Antippen einer Mitteilung.
    var preview: ContentTarget?
    /// Wird nach dem Schließen der Vorschau geöffnet.
    var contentAfterPreview: ContentTarget?
    /// Wartet, bis die App entsperrt ist.
    var pendingTarget: ContentTarget?
    /// Aktion aus dem Kontrollzentrum; wartet wie `pendingTarget` auf das Entsperren.
    var pendingAction: QuickAction?
    /// Zeigt das Tageszeit-Design kurz zu einer anderen Stunde.
    var previewHour: Double?
    /// Begrüßung, die gerade aus den Einstellungen heraus angesehen wird.
    var previewScene: DayScene?
    var toast: Toast?
    var wakeAlarmID: UUID?
    var morePath = NavigationPath()
}

