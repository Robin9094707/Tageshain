import Foundation
import SwiftUI
import TageshainCore
import WidgetKit

/// Fachliche Aktionen, die Oberfläche, Mitteilungen, Widgets und Siri gemeinsam nutzen.
extension AppModel {
    // MARK: Erinnerungen

    func complete(_ reminder: Reminder) {
        var r = reminder
        r.complete(now: .now, calendar: workCalendar)
        r.updatedAt = .now
        save(r)
        Haptics.play(.success)
        if dueTodayReminders.isEmpty, settings.easterEggs { celebration += 1 }
    }

    func reopen(_ reminder: Reminder) {
        var r = reminder
        r.reopen()
        r.updatedAt = .now
        save(r)
        Haptics.play(.tap)
    }

    func moveToTomorrow(_ list: [Reminder]) {
        save(list.map { r in
            var copy = r
            copy.moveToTomorrow(now: .now)
            copy.updatedAt = .now
            return copy
        })
    }

    func snooze(_ reminder: Reminder, minutes: Int) {
        var r = reminder
        r.snoozedUntil = Date.now.addingTimeInterval(Double(minutes) * 60)
        r.notifies = true
        save(r)
    }

    func trash(_ list: [Reminder]) {
        save(list.map { r in
            var copy = r
            copy.trashedAt = .now
            return copy
        })
    }

    // MARK: Timer

    func startTimer(_ item: TimerItem) {
        var t = item
        if t.isTemplate {
            t.id = UUID()
            t.isTemplate = false
        }
        t.start(now: .now)
        replace(t)
        Haptics.play(.toggle)
    }

    func pauseTimer(_ item: TimerItem) {
        guard var t = timers.first(where: { $0.id == item.id }) else { return }
        t.pause(now: .now)
        alarmService.pause(t)
        save(t)
        Haptics.play(.tap)
    }

    func resumeTimer(_ item: TimerItem) {
        guard var t = timers.first(where: { $0.id == item.id }) else { return }
        t.resume(now: .now)
        if alarmService.resume(t) { save(t) } else { replace(t) }
    }

    func addTime(_ seconds: TimeInterval, to item: TimerItem) {
        guard var t = timers.first(where: { $0.id == item.id }) else { return }
        t.add(seconds, now: .now)
        replace(t)
    }

    func resetTimer(_ item: TimerItem) {
        guard var t = timers.first(where: { $0.id == item.id }) else { return }
        alarmService.cancel(t.systemAlarmID)
        t.systemAlarmID = nil
        t.reset()
        save(t)
    }

    func removeTimer(_ item: TimerItem) {
        alarmService.cancel(timers.first { $0.id == item.id }?.systemAlarmID)
        delete(item)
    }

    /// Neue Laufzeit bedeutet einen neuen Systemalarm.
    private func replace(_ item: TimerItem) {
        var t = item
        alarmService.cancel(t.systemAlarmID)
        t.systemAlarmID = t.phase == .running ? UUID() : nil
        save(t)
        guard t.phase == .running else { return }
        Task {
            await alarmService.scheduleTimer(t)
            await syncNow()
        }
    }

    // MARK: Wecker

    func confirmAwake(_ id: UUID) {
        guard var a = alarms.first(where: { $0.id == id }) else { return }
        // Rund um Mitternacht kann der Alarm noch zum Vortag gehören.
        let recent = Set(a.confirmedDays.filter { $0 >= today.adding(-2) })
        a.confirmedDays = recent.union([today, Day(.now.addingTimeInterval(-3600))])
        save(a)
        router.wakeAlarmID = nil
    }

    // MARK: Einkauf

    func defaultShoppingList() -> ShoppingList {
        if let list = shoppingLists.first(where: { !$0.isArchived }) { return list }
        var list = ShoppingList(name: "Einkauf")
        list.createdAt = .now
        save(list)
        return list
    }

    func addShopping(_ items: [ShoppingItem], to id: UUID? = nil) {
        guard !items.isEmpty else { return }
        var list = shoppingLists.first { $0.id == id } ?? defaultShoppingList()
        list.items += items
        save(list)
    }

    func toggleShoppingItem(_ itemID: UUID) {
        guard var list = shoppingLists.first(where: { $0.items.contains { $0.id == itemID } }),
              let i = list.items.firstIndex(where: { $0.id == itemID }) else { return }
        list.items[i].isDone.toggle()
        save(list)
        Haptics.play(.selection)
    }

    // MARK: Routinen

    func startRoutine(_ id: UUID) {
        guard var r = routines.first(where: { $0.id == id }), !r.steps.isEmpty else { return }
        if r.run == nil { r.run = RoutineRun(now: .now) }
        save(r)
        Task { await SessionActivityService.refresh(self) }
    }

    func finishRoutineStep(_ id: UUID, skipping: Bool = false) {
        guard var r = routines.first(where: { $0.id == id }), var run = r.run, let step = r.currentStep else { return }
        if skipping { run.skippedSteps.append(step.id) } else { run.doneSteps.append(step.id) }
        run.stepStartedAt = .now
        run.pausedAt = nil
        r.run = run
        if r.currentStep == nil {
            var log = RoutineLog()
            log.routineID = r.id
            log.day = Day(run.startedAt)
            log.doneSteps = run.doneSteps.count
            log.totalSteps = r.steps.count
            log.finishedAt = .now
            save(log)
            r.run = nil
            if settings.easterEggs { celebration += 1 }
            Haptics.play(.success)
        } else {
            Haptics.play(.selection)
        }
        save(r)
        Task { await SessionActivityService.refresh(self) }
    }

    func toggleRoutinePause(_ id: UUID) {
        guard var r = routines.first(where: { $0.id == id }), var run = r.run else { return }
        if let paused = run.pausedAt {
            run.stepStartedAt = run.stepStartedAt.addingTimeInterval(Date.now.timeIntervalSince(paused))
            run.pausedAt = nil
        } else {
            run.pausedAt = .now
        }
        r.run = run
        save(r)
        Task { await SessionActivityService.refresh(self) }
    }

    func cancelRoutine(_ id: UUID) {
        guard var r = routines.first(where: { $0.id == id }) else { return }
        r.run = nil
        save(r)
        Task { await SessionActivityService.refresh(self) }
    }

    // MARK: Therapie

    func updateRun(_ id: UUID, _ change: (inout TherapySession) -> Void) {
        guard var s = sessions.first(where: { $0.id == id }) else { return }
        change(&s)
        save(s)
        Task { await SessionActivityService.refresh(self) }
    }

    func startTherapy(_ session: TherapySession) {
        updateRun(session.id) {
            $0.segments = therapyPlan(for: $0)
            $0.run = TherapyRun(segments: $0.segments, duration: $0.durationMinutes, now: .now)
        }
    }

    /// Gemeinsame Einteilung, angepasst an die Dauer und mit eigenen IDs.
    private func commonTherapyPlan(minutes: Int) -> [TherapySegment] {
        let example = TherapyLayout.examples[0]
        let hasOwn = !settings.therapyPlanSegments.isEmpty
        return TherapyLayout.fitted(hasOwn ? settings.therapyPlanSegments : example.segments, from: hasOwn ? settings.therapyPlanMinutes : example.durationMinutes, to: minutes)
            .map { var s = $0; s.id = UUID(); return s }
    }

    /// Eigene Abschnitte des Termins, sonst die gemeinsame Einteilung.
    func therapyPlan(for session: TherapySession) -> [TherapySegment] {
        session.segments.isEmpty ? commonTherapyPlan(minutes: session.durationMinutes) : session.segments
    }

    /// Falsch, sobald ein Termin eine abweichende, eigene Einteilung hat.
    func followsTherapyPlan(_ session: TherapySession) -> Bool {
        session.segments.isEmpty || TherapyLayout.isSamePlan(session.segments, commonTherapyPlan(minutes: session.durationMinutes))
    }

    /// Sichert die Einteilung eines Termins und überträgt sie auf Wunsch auf alle kommenden Termine ohne eigene Einteilung.
    func saveTherapyPlan(_ session: TherapySession, forAll: Bool) {
        guard forAll, !session.segments.isEmpty else { return save(session) }
        let followers = sessions.filter { s in
            s.id != session.id && s.run == nil && s.nextDay(from: today, calendar: workCalendar) != nil && followsTherapyPlan(s)
        }
        updateSettings {
            $0.therapyPlanSegments = session.segments
            $0.therapyPlanMinutes = session.durationMinutes
        }
        save([session] + followers.map { var s = $0; s.segments = commonTherapyPlan(minutes: s.durationMinutes); return s })
    }

    /// Sichert einen Termin; neue übernehmen die gemeinsame Einteilung, geänderte Dauern passen die Abschnitte an.
    func saveTherapy(_ session: TherapySession) {
        var s = session
        if s.segments.isEmpty {
            s.segments = commonTherapyPlan(minutes: s.durationMinutes)
        } else if let old = sessions.first(where: { $0.id == s.id }), old.durationMinutes != s.durationMinutes, old.segments == s.segments {
            s.segments = TherapyLayout.isSamePlan(s.segments, commonTherapyPlan(minutes: old.durationMinutes))
                ? commonTherapyPlan(minutes: s.durationMinutes) : TherapyLayout.fitted(s.segments, from: old.durationMinutes, to: s.durationMinutes)
        }
        save(s)
    }

    // MARK: Befehle von außen

    func handle(_ command: IntentCommand) async {
        switch command {
        case .alarmStopped: break
        case .openWakeTask(let id):
            router.wakeAlarmID = id
        case .pauseTimer(let id):
            if let t = timers.first(where: { $0.id == id }) { pauseTimer(t) }
        case .resumeTimer(let id):
            if let t = timers.first(where: { $0.id == id }) { resumeTimer(t) }
        case .stopTimer(let id):
            if let t = timers.first(where: { $0.id == id }) { resetTimer(t) }
        case .completeReminder(let id):
            if let r = reminders.first(where: { $0.id == id && $0.isActive }) { complete(r) }
        case .toggleShoppingItem(let id): toggleShoppingItem(id)
        case .confirmCommitment(let id):
            if commitments.first(where: { $0.id == id })?.confirmation == .tap { answer(id, on: today, isDone: true) }
        case .sessionPauseResume(let id):
            if routines.contains(where: { $0.id == id }) { toggleRoutinePause(id) } else {
                updateRun(id) { s in
                    if s.run?.pausedAt == nil { s.run?.pause(now: .now) } else { s.run?.resume(now: .now) }
                }
            }
        case .open(let action):
            router.pendingAction = action
            showPendingTarget()
        case .startTimer(let minutes): startTimer(TimerItem(name: "Timer", duration: Double(min(max(minutes, 1), 600)) * 60))
        case .setAlarm(let id, let isOn):
            if let a = alarms.first(where: { $0.id == id }), a.isEnabled != isOn { AlarmRow.toggle(a, on: isOn, model: self) }
        case .sessionNext(let id):
            if routines.contains(where: { $0.id == id }) { finishRoutineStep(id) } else { updateRun(id) { $0.run?.skip(now: .now) } }
        }
        await syncNow()
    }

    func handle(_ action: NotificationService.Action) async {
        switch action {
        case .complete(let id):
            if let r = reminders.first(where: { $0.id == id && $0.isActive }) { complete(r) }
        case .snooze(let id, let minutes):
            if let r = reminders.first(where: { $0.id == id }) { snooze(r, minutes: minutes) } else { snoozeCommitment(id, minutes: minutes) }
        case .tomorrow(let id):
            if let r = reminders.first(where: { $0.id == id }) { moveToTomorrow([r]) }
        case .open(let kind, let id, let day): open(kind, id: id, day: day)
        case .confirm(let id, let day):
            // Strengere Bestätigungen gehen nur in der App.
            if commitments.first(where: { $0.id == id })?.confirmation == .tap { answer(id, on: day, isDone: true) } else { open(.commitment, id: id, day: day) }
        case .skip(let id, let day): answer(id, on: day, isDone: false)
        }
        await syncNow()
    }

    func handleLocation(placeID: UUID, event: LocationRule.Event) {
        let now = Date.now
        for rule in locationRules where rule.placeID == placeID && rule.needsBackgroundEvaluation && rule.shouldTrigger(event: event, now: now) {
            var copy = rule
            copy.lastTriggered = now
            save(copy)
            notifications.deliverNow(rule: rule, place: places.first { $0.id == placeID }, preference: settings.notificationPreferences["location"])
        }
    }

    func open(url: URL) {
        guard url.scheme == "tageshain" else { return }
        // Direkter Eintrag, zum Beispiel tageshain://commitment/<Kennung> aus einem Widget.
        if let host = url.host(), let kind = NotificationKind(rawValue: host), let id = UUID(uuidString: url.lastPathComponent) { return open(kind, id: id) }
        switch url.host() {
        case "planner": router.openTimeline(on: today, minute: TimeOfDay(.now).minutes)
        case "alarms":
            router.tab = .alarms
            router.alarmSection = 0
        case "timers":
            router.tab = .alarms
            router.alarmSection = 1
        case "reminders":
            router.tab = .lists
            router.listSection = 0
        case "shopping":
            router.tab = .lists
            router.listSection = 1
        case "routines":
            router.tab = .lists
            router.listSection = 2
        case "therapy": openMore(.therapy)
        case "commitments": openMore(.commitments)
        case "countdowns": openMore(.countdowns)
        case "departures": openMore(.departures)
        case "studio": openMore(.studio)
        default: router.tab = .today
        }
    }

    // MARK: Widgets

    /// Inhalt für Widgets. Die Vorschau in der App zeigt Titel immer.
    func makeSnapshot(showTitles: Bool) -> SharedSnapshot {
        let now = Date.now
        let calendar = workCalendar
        var s = SharedSnapshot()
        s.updatedAt = now
        s.accentHex = Theme.palette(for: settings.appearance).accentHex
        func item(_ r: Reminder) -> SharedSnapshot.Item {
            .init(id: r.id, title: showTitles ? r.title : "Aufgabe", date: r.dueDay.map { $0.date(at: r.dueTime ?? .midnight) }, symbol: r.symbol,
                  colorHex: r.colorHex ?? category(r.categoryID)?.colorHex ?? s.accentHex, isAllDay: r.dueTime == nil)
        }
        let due = ReminderGrouping.sorted(dueTodayReminders, by: .due)
        s.openTodayCount = due.count
        s.openToday = due.prefix(6).map(item)
        s.doneToday = completedTodayCount
        s.upcomingReminders = ReminderGrouping.sorted(openReminders.filter { r in r.dueDay.map { $0.date(at: r.dueTime ?? TimeOfDay(23, 59)) > now } ?? false }, by: .due)
            .prefix(6).map(item)
        for offset in 0..<7 {
            let day = today.adding(offset)
            for e in events(on: day) where s.events.count < 8 {
                let start = day.date(at: e.isAllDay ? .midnight : e.start)
                if !e.isAllDay, start.addingTimeInterval(Double(e.durationMinutes) * 60) < now { continue }
                s.events.append(.init(id: e.id, title: showTitles ? e.title : "Termin", date: start, symbol: e.symbol,
                                      colorHex: e.colorHex ?? category(e.categoryID)?.colorHex ?? s.accentHex, isAllDay: e.isAllDay))
            }
        }
        s.alarms = alarms.compactMap { a -> SharedSnapshot.Item? in
            AlarmPlanner.nextFire(a, after: now, calendar: calendar).map {
                .init(id: a.id, title: showTitles ? a.name : "Wecker", date: $0.date, symbol: a.symbol, colorHex: a.colorHex)
            }
        }.sorted { ($0.date ?? now) < ($1.date ?? now) }.prefix(4).map { $0 }
        if let list = shoppingLists.first(where: { !$0.isArchived && !$0.openItems.isEmpty }) ?? shoppingLists.first(where: { !$0.isArchived }) {
            s.shoppingName = showTitles ? list.name : "Einkauf"
            s.shoppingTotal = list.items.count
            s.shoppingDone = list.items.count - list.openItems.count
            s.shoppingOpen = list.openItems.prefix(6).map {
                .init(id: $0.id, title: showTitles ? $0.name : "Artikel", date: nil, symbol: $0.category.symbol, colorHex: list.colorHex)
            }
        }
        if let r = routines.first(where: { $0.run != nil }) ?? routines.first(where: { $0.isDue(on: today, calendar: calendar) }) {
            let done = r.run.map { $0.doneSteps.count + $0.skippedSteps.count } ?? routineLogs.last { $0.routineID == r.id && $0.day == today }?.doneSteps ?? 0
            s.routine = .init(name: showTitles ? r.name : "Routine", symbol: r.symbol, done: done, total: r.steps.count)
        }
        if let v = vacations.filter({ $0.type == .vacation && $0.endDay >= today }).min(by: { $0.startDay < $1.startDay }) {
            s.vacationTitle = showTitles ? v.title : "Urlaub"
            s.vacationStart = v.startDay.date()
            s.vacationEnd = v.endDay.adding(1).date()
        }
        s.plans = (0..<3).map { offset in
            let day = today.adding(offset)
            var input = timelineInput
            input.therapy = []
            return SharedSnapshot.DayPlan(day: day, entries: TimelineBuilder.items(on: day, input, calendar: calendar).map { i in
                .init(id: i.id, title: showTitles ? i.title : "Eintrag", symbol: showTitles ? i.symbol : "circle.fill", colorHex: colorHex(for: i), start: i.start, minutes: i.minutes, isDone: i.isDone)
            }, commitments: commitments.filter { ![.notDue, .skipped].contains($0.state(on: day, calendar: calendar)) }.map { c in
                .init(id: c.id, title: showTitles ? c.title : "Vorhaben", symbol: showTitles ? c.symbol : "checkmark.seal.fill", colorHex: c.colorHex, time: c.time, isDone: c.state(on: day, calendar: calendar) == .done, needsApp: c.confirmation != .tap)
            })
        }
        s.countdowns = upcomingCountdowns.map { entry in
            var c = entry.item
            if !showTitles { c.title = "Vorfreude"; c.symbol = "gift.fill"; c.photoID = nil }
            return c
        }
        s.designs = designs.map { d in
            var d = d
            if !showTitles { d.photoID = nil; if d.content == .text { d.text = "Tageshain" } }
            return d
        }
        s.alarmStates = alarms.map { .init(id: $0.id, name: showTitles ? $0.name : "Wecker", time: $0.time, isOn: $0.isEnabled) }
        let week = grove(containing: today)
        s.groveStart = week.start
        s.groveCounts = week.counts
        return s
    }

    /// Legt nur die Bilder in die App-Gruppe, die ein Widget wirklich zeigt.
    private func publishPhotos(_ s: SharedSnapshot) {
        guard var folder = SharedSnapshot.photoFolder else { return }
        let wanted = Set((s.countdowns.compactMap(\.photoID) + s.designs.compactMap(\.photoID)).map(\.uuidString))
        let files = FileManager.default
        let present = Set(((try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).map { $0.deletingPathExtension().lastPathComponent })
        guard wanted != present else { return }
        try? files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        for name in present.subtracting(wanted) { try? files.removeItem(at: folder.appending(path: name + ".jpg")) }
        for photo in photos where wanted.subtracting(present).contains(photo.id.uuidString) {
            try? PhotoTool.jpeg(from: photo.jpeg, maxPixel: 1400)?.write(to: folder.appending(path: "\(photo.id.uuidString).jpg"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    func writeSnapshot() {
        let s = makeSnapshot(showTitles: settings.widgetsShowTitles)
        publishPhotos(s)
        if s.write() || lastSnapshotDay != today {
            lastSnapshotDay = today
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
        }
    }
}
