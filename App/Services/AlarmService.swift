import ActivityKit
import AlarmKit
import Foundation
import Observation
import SwiftUI
import TageshainCore

/// Bildet den Soll-Zustand aus `AlarmPlanner` auf AlarmKit ab.
/// Einzige Stelle der App, die Systemalarme anlegt oder entfernt.
@MainActor
@Observable
final class AlarmService {
    enum Authorization { case notDetermined, denied, authorized }

    private(set) var authorization: Authorization = .notDetermined
    private(set) var plan = AlarmPlan(alarms: [], plannedUntil: [:], truncated: [])
    private(set) var systemAlarmCount = 0
    private(set) var lastSync: Date?
    private(set) var lastError: String?
    /// Wecker, für die mindestens eine Anmeldung fehlgeschlagen ist.
    private(set) var failed: Set<UUID> = []

    @ObservationIgnored private var isSyncing = false
    @ObservationIgnored private var needsAnotherSync = false
    @ObservationIgnored private let isDisabled = ProcessInfo.processInfo.arguments.contains("-uitest")

    /// Merkt sich, welche Systemalarme aus welchem Bereich stammen.
    @ObservationIgnored private var managed: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "managedSystemAlarms") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "managedSystemAlarms") }
    }

    // MARK: Berechtigung

    func refreshAuthorization() async {
        switch AlarmManager.shared.authorizationState {
        case .authorized: authorization = .authorized
        case .denied: authorization = .denied
        case .notDetermined: authorization = .notDetermined
        @unknown default: authorization = .notDetermined
        }
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        guard !isDisabled else { return false }
        do {
            _ = try await AlarmManager.shared.requestAuthorization()
        } catch {
            lastError = "iOS hat die Anfrage für Wecker nicht verarbeitet."
        }
        await refreshAuthorization()
        return authorization == .authorized
    }

    // MARK: Abgleich

    func sync(alarms: [AlarmDefinition], timers: [TimerItem], sessions: [TherapySession], calendar: WorkCalendar, discreetTherapy: Bool) async {
        if isSyncing {
            needsAnotherSync = true
            return
        }
        isSyncing = true
        defer { isSyncing = false }
        await refreshAuthorization()
        let now = Date.now
        plan = AlarmPlanner.plan(alarms, now: now, calendar: calendar)
        guard authorization == .authorized, !isDisabled else { return }

        let manager = AlarmManager.shared
        guard let current = try? manager.alarms else {
            lastError = "Die Systemwecker konnten nicht gelesen werden."
            return
        }
        lastError = nil
        failed = []
        let existing = Dictionary(current.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var known = managed
        let therapy = therapyAlarms(sessions, now: now)
        let timerIDs = Set(timers.filter { $0.phase == .running || $0.phase == .paused }.compactMap(\.systemAlarmID))
        let wanted = Set(plan.alarms.map(\.id)).union(therapy.map(\.id)).union(timerIDs)
        let activeSources = Set(alarms.filter(\.isEnabled).map(\.id.uuidString))

        for alarm in current where !wanted.contains(alarm.id) {
            let source = known[alarm.id.uuidString]
            // Klingelnde oder schlummernde Wecker laufen zu Ende, solange ihr Wecker noch aktiv ist.
            if alarm.state != .scheduled, let source, activeSources.contains(source) || timers.contains(where: { $0.id.uuidString == source }) { continue }
            try? manager.cancel(id: alarm.id)
            known[alarm.id.uuidString] = nil
        }

        let byID = Dictionary(alarms.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for item in plan.alarms where existing[item.id] == nil {
            guard let definition = byID[item.alarmID] else { continue }
            do {
                _ = try await manager.schedule(id: item.id, configuration: configuration(definition, item))
                known[item.id.uuidString] = item.alarmID.uuidString
            } catch let error as AlarmManager.AlarmError where error == .maximumLimitReached {
                lastError = "iOS erlaubt gerade keine weiteren Wecker. Weitere Termine werden beim nächsten Öffnen geplant."
                failed.insert(item.alarmID)
                break
            } catch {
                lastError = "Mindestens ein Wecker konnte nicht bei iOS angemeldet werden."
                failed.insert(item.alarmID)
            }
        }
        for item in therapy where existing[item.id] == nil {
            let title = discreetTherapy ? "Zeitabschnitt beendet" : "\(item.name) beendet"
            let attributes = AlarmAttributes(presentation: AlarmPresentation(alert: Self.alert(title: title)),
                                             metadata: TageshainAlarmMetadata(purpose: .therapy, name: title, symbol: "circle.dotted", sourceID: item.source.uuidString),
                                             tintColor: Color(hex: "#7A5BB0"))
            _ = try? await manager.schedule(id: item.id, configuration: .alarm(schedule: .fixed(item.date), attributes: attributes))
            known[item.id.uuidString] = item.source.uuidString
        }

        let after = (try? manager.alarms) ?? []
        let ids = Set(after.map(\.id.uuidString))
        managed = known.filter { ids.contains($0.key) }
        systemAlarmCount = after.count
        lastSync = .now
        if needsAnotherSync {
            needsAnotherSync = false
            isSyncing = false
            await sync(alarms: alarms, timers: timers, sessions: sessions, calendar: calendar, discreetTherapy: discreetTherapy)
        }
    }

    private struct TherapyAlarm { let id: UUID, source: UUID, date: Date, name: String }

    private func therapyAlarms(_ sessions: [TherapySession], now: Date) -> [TherapyAlarm] {
        sessions.flatMap { s -> [TherapyAlarm] in
            guard let run = s.run else { return [] }
            return run.upcomingBoundaries(now: now).filter { run.segments[$0.index].signal == .alarm }.map {
                TherapyAlarm(id: StableID.uuid("therapy|\(s.id)|\($0.index)|\(Int($0.date.timeIntervalSince1970))"),
                             source: s.id, date: $0.date, name: run.segments[$0.index].name)
            }
        }
    }

    // MARK: Darstellung

    static func alert(title: String, secondary: AlarmButton? = nil, behavior: AlarmPresentation.Alert.SecondaryButtonBehavior? = nil) -> AlarmPresentation.Alert {
        let text = LocalizedStringResource(stringLiteral: title)
        if #available(iOS 26.1, *) {
            return AlarmPresentation.Alert(title: text, secondaryButton: secondary, secondaryButtonBehavior: behavior)
        }
        return AlarmPresentation.Alert(title: text, stopButton: AlarmButton(text: "Stopp", textColor: .white, systemImageName: "stop.fill"),
                                       secondaryButton: secondary, secondaryButtonBehavior: behavior)
    }

    private static func sound(_ name: String) -> AlertConfiguration.AlertSound {
        name.isEmpty ? .default : .named(name)
    }

    private func configuration(_ a: AlarmDefinition, _ item: PlannedAlarm) -> AlarmManager.AlarmConfiguration<TageshainAlarmMetadata> {
        let title = item.followUp > 0 ? "\(a.name) – noch wach?" : a.name
        let schedule: Alarm.Schedule
        switch item.trigger {
        case .fixed(let date): schedule = .fixed(date)
        case .weekly(let time, let days):
            let names: [Locale.Weekday] = [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday]
            schedule = .relative(.init(time: .init(hour: time.hour, minute: time.minute), repeats: .weekly(days.sorted().map { names[$0 - 1] })))
        }
        let metadata = TageshainAlarmMetadata(purpose: .alarm, name: a.name, symbol: a.symbol, sourceID: a.id.uuidString)
        let tint = Color(hex: a.colorHex)
        let stop = AlarmStoppedIntent(sourceID: a.id.uuidString)

        if a.wakeTask.isActive {
            let button = AlarmButton(text: "Aufgabe lösen", textColor: .white, systemImageName: "brain.head.profile")
            let presentation = AlarmPresentation(alert: Self.alert(title: title, secondary: button, behavior: .custom))
            return .init(schedule: schedule, attributes: AlarmAttributes(presentation: presentation, metadata: metadata, tintColor: tint),
                         stopIntent: stop, secondaryIntent: OpenWakeTaskIntent(sourceID: a.id.uuidString), sound: Self.sound(a.sound))
        }
        guard a.allowsSnooze else {
            return .init(schedule: schedule, attributes: AlarmAttributes(presentation: AlarmPresentation(alert: Self.alert(title: title)), metadata: metadata, tintColor: tint),
                         stopIntent: stop, sound: Self.sound(a.sound))
        }
        let button = AlarmButton(text: "Schlummern", textColor: .white, systemImageName: "zzz")
        let presentation = AlarmPresentation(alert: Self.alert(title: title, secondary: button, behavior: .countdown),
                                             countdown: .init(title: "Schlummert"))
        return .init(countdownDuration: .init(preAlert: nil, postAlert: Double(max(1, a.snoozeMinutes)) * 60), schedule: schedule,
                     attributes: AlarmAttributes(presentation: presentation, metadata: metadata, tintColor: tint),
                     stopIntent: stop, sound: Self.sound(a.sound))
    }

    // MARK: Timer

    /// `true`, wenn ein Systemalarm den Ablauf meldet und keine Mitteilung nötig ist.
    func covers(_ timer: TimerItem) -> Bool {
        guard authorization == .authorized, !isDisabled, let id = timer.systemAlarmID else { return false }
        return (try? AlarmManager.shared.alarms.contains { $0.id == id }) ?? false
    }

    func scheduleTimer(_ timer: TimerItem) async {
        guard !isDisabled, let id = timer.systemAlarmID else { return }
        if authorization == .notDetermined { await requestAuthorization() }
        guard authorization == .authorized else { return }
        let remaining = timer.remaining(now: .now)
        guard remaining >= 1 else { return }
        let title = LocalizedStringResource(stringLiteral: timer.name)
        let presentation = AlarmPresentation(
            alert: Self.alert(title: timer.name),
            countdown: .init(title: title, pauseButton: AlarmButton(text: "Pause", textColor: .white, systemImageName: "pause.fill")),
            paused: .init(title: title, resumeButton: AlarmButton(text: "Weiter", textColor: .white, systemImageName: "play.fill")))
        let attributes = AlarmAttributes(presentation: presentation,
                                         metadata: TageshainAlarmMetadata(purpose: .timer, name: timer.name, symbol: timer.symbol, sourceID: timer.id.uuidString),
                                         tintColor: Color(hex: timer.colorHex))
        do {
            _ = try await AlarmManager.shared.schedule(id: id, configuration: .timer(duration: remaining, attributes: attributes))
            managed[id.uuidString] = timer.id.uuidString
        } catch {
            lastError = "Der Timer konnte nicht als Systemtimer gestartet werden. Du erhältst stattdessen eine Mitteilung."
        }
    }

    func pause(_ timer: TimerItem) {
        guard let id = timer.systemAlarmID else { return }
        try? AlarmManager.shared.pause(id: id)
    }

    /// `false`: Der Systemtimer fehlt und muss neu angelegt werden.
    func resume(_ timer: TimerItem) -> Bool {
        guard covers(timer), let id = timer.systemAlarmID else { return false }
        return (try? AlarmManager.shared.resume(id: id)) != nil
    }

    func cancel(_ id: UUID?) {
        guard let id, !isDisabled else { return }
        try? AlarmManager.shared.cancel(id: id)
    }
}
