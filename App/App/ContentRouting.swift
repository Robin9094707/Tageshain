import SwiftUI
import TageshainCore

/// Ziel einer Mitteilung oder eines Widgets.
struct ContentTarget: Hashable, Identifiable {
    var kind: NotificationKind
    var id: UUID
    var day: Day
}

enum MoreTarget: Hashable { case therapy, commitments, countdowns, studio, departures, lastTimes, things, toolbox, level, ruler, counters, money, decision }

extension AppModel {
    /// Einstieg für angetippte Mitteilungen. Ist die App geschützt, wartet das Ziel bis zum Entsperren.
    func open(_ kind: NotificationKind, id: UUID, day: Day? = nil) {
        router.pendingTarget = ContentTarget(kind: kind, id: id, day: day ?? today)
        showPendingTarget()
    }

    func showPendingTarget() {
        guard settings.hasOnboarded, lock.isUnlocked || !settings.locksApp else { return }
        if let action = router.pendingAction {
            router.pendingAction = nil
            // Ein offener Editor bleibt unangetastet.
            if router.sheet == nil { perform(action) }
        }
        guard let target = router.pendingTarget else { return }
        router.pendingTarget = nil
        guard exists(target) else {
            alertMessage = "Dieser Eintrag ist nicht mehr vorhanden."
            return
        }
        // Eine Bestätigung ist selbst schon der Inhalt.
        if settings.notificationOpensPreview || target.kind == .commitment { router.preview = target } else { openContent(target) }
    }

    func isAvailable(_ action: QuickAction) -> Bool {
        switch action {
        case .therapy: settings.therapyEnabled
        case .assistant: settings.assistantEnabled
        default: true
        }
    }

    /// Tag, für den gerade etwas Neues angelegt wird: in Planung und einfacher Tagesansicht der gezeigte, sonst heute.
    var addingDay: Day { router.tab == .planner || (settings.simpleMode && router.tab == .today) ? router.plannerDay : today }

    /// Neuer Eintrag aus dem zentralen Plus.
    func add(_ action: QuickAction) {
        router.isAdding = false
        perform(action, on: addingDay, temporaryAlarm: false)
    }

    /// Schnellaktion von der Startseite oder aus dem Kontrollzentrum.
    func perform(_ action: QuickAction, on chosen: Day? = nil, temporaryAlarm: Bool = true) {
        let day = chosen ?? today
        switch action {
        case .reminder: router.sheet = .reminder(Reminder(title: "", dueDay: day))
        case .alarm:
            var alarm = AlarmDefinition(name: "Wecker", time: TimeOfDay(7))
            alarm.isTemporary = temporaryAlarm
            if day > today { alarm.onceDay = day }
            router.sheet = .alarm(alarm)
        case .timer: router.sheet = .timer
        case .event: router.sheet = .event(PlannerEvent(title: "", day: day, start: TimeOfDay(day == today ? min(TimeOfDay(.now).hour + 1, 23) : 9), duration: 60))
        case .shopping: router.sheet = .shopping(nil)
        case .routine:
            var routine = Routine()
            routine.startDay = today
            router.sheet = .routine(routine)
        case .breathing: router.sheet = .breathing
        case .commitment: router.sheet = .commitment(newCommitment())
        case .countdown: router.sheet = .countdown(newCountdown())
        case .therapy:
            guard settings.therapyEnabled else { return }
            var session = TherapySession()
            session.day = day
            router.sheet = .therapy(session)
        case .planner:
            router.openTimeline(on: today, minute: TimeOfDay(.now).minutes)
        case .grove: router.sheet = .grove
        case .assistant: if settings.assistantEnabled { router.sheet = .assistant }
        case .departure: router.sheet = .departure(newDeparture(on: day))
        case .lastTime: router.sheet = .lastTime(LastTime())
        case .storedThing: router.sheet = .storedThing(StoredThing())
        }
    }

    func exists(_ t: ContentTarget) -> Bool {
        switch t.kind {
        case .reminder: reminders.contains { $0.id == t.id && $0.trashedAt == nil }
        case .event, .household: events.contains { $0.id == t.id }
        case .routine: routines.contains { $0.id == t.id }
        case .therapy, .therapySegment: sessions.contains { $0.id == t.id }
        case .timer: timers.contains { $0.id == t.id }
        case .shopping: shoppingLists.contains { $0.id == t.id }
        case .location: locationRules.contains { $0.id == t.id }
        case .commitment: commitments.contains { $0.id == t.id }
        case .countdown: countdowns.contains { $0.id == t.id }
        case .departure: departures.contains { $0.id == t.id }
        }
    }

    /// Wechselt in den passenden Bereich und öffnet den Eintrag. Ein offener Editor bleibt unangetastet.
    func openContent(_ t: ContentTarget) {
        func present(_ sheet: Router.Sheet?) { if router.sheet == nil { router.sheet = sheet } }
        switch t.kind {
        case .reminder:
            router.tab = .lists
            router.listSection = 0
            present(reminders.first { $0.id == t.id }.map(Router.Sheet.reminder))
        case .event, .household:
            router.tab = .planner
            router.plannerDay = eventDay(t)
            present(events.first { $0.id == t.id }.map(Router.Sheet.event))
        case .routine:
            router.tab = .lists
            router.listSection = 2
            if let r = routines.first(where: { $0.id == t.id }) { present(r.run != nil ? .runRoutine(r.id) : .routine(r)) }
        case .therapy, .therapySegment: openMore(.therapy)
        case .timer:
            router.tab = .alarms
            router.alarmSection = 1
        case .shopping:
            router.tab = .lists
            router.listSection = 1
        case .location:
            let rule = locationRules.first { $0.id == t.id }
            router.tab = .lists
            router.listSection = rule?.shoppingListID != nil ? 1 : 0
            present(rule?.reminderID.flatMap { id in reminders.first { $0.id == id && $0.trashedAt == nil } }.map(Router.Sheet.reminder))
        case .commitment: openMore(.commitments)
        case .countdown: present(countdowns.first { $0.id == t.id }.map(Router.Sheet.countdown))
        case .departure: present(.runDeparture(t.id))
        }
    }

    func openMore(_ target: MoreTarget) {
        router.tab = .more
        router.morePath = NavigationPath([target])
    }

    /// Tag des Vorkommens, zu dem die Mitteilung gehört.
    func eventDay(_ t: ContentTarget) -> Day {
        guard let e = events.first(where: { $0.id == t.id }) else { return t.day }
        return e.recurrence.repeats ? e.recurrence.next(from: t.day, start: e.day, calendar: workCalendar) ?? t.day : e.day
    }

    // MARK: Zeitleiste

    /// Therapie erscheint nur, wenn der Bereich gerade offen ist.
    var timelineInput: TimelineBuilder.Input {
        var input = TimelineBuilder.Input()
        input.events = settings.householdEnabled ? events : events.filter { $0.style != .household }
        input.reminders = reminders
        input.alarms = alarms
        input.routines = routines
        input.commitments = commitments
        input.departures = departures
        input.therapy = settings.therapyEnabled && (!settings.locksTherapy || lock.isTherapyUnlocked) ? sessions : []
        return input
    }

    func timeline(on day: Day) -> [TimelineItem] { TimelineBuilder.items(on: day, timelineInput, calendar: workCalendar) }

    func colorHex(for item: TimelineItem) -> String {
        if let hex = item.colorHex { return hex }
        let category: UUID? = switch item.source {
        case .event: events.first { $0.id == item.sourceID }?.categoryID
        case .reminder: reminders.first { $0.id == item.sourceID }?.categoryID
        default: nil
        }
        return self.category(category)?.colorHex ?? Theme.palette(for: settings.appearance).accentHex
    }

    func open(_ item: TimelineItem, on day: Day) {
        Haptics.play(.tap)
        switch item.source {
        case .event: router.sheet = events.first { $0.id == item.sourceID }.map(Router.Sheet.event)
        case .reminder: router.sheet = reminders.first { $0.id == item.sourceID }.map(Router.Sheet.reminder)
        case .alarm: router.sheet = alarms.first { $0.id == item.sourceID }.map(Router.Sheet.alarm)
        case .routine: router.preview = ContentTarget(kind: .routine, id: item.sourceID, day: day)
        case .commitment: router.preview = ContentTarget(kind: .commitment, id: item.sourceID, day: day)
        case .therapy: openMore(.therapy)
        case .departure: router.sheet = .runDeparture(item.sourceID)
        }
    }

    // MARK: Dranbleiben

    func answer(_ id: UUID, on day: Day, isDone: Bool) {
        guard var c = commitments.first(where: { $0.id == id }) else { return }
        c.answer(on: day, isDone: isDone, now: .now)
        save(c)
        Haptics.play(isDone ? .success : .tap)
        if isDone { router.toast = Toast(symbol: c.symbol, title: "Geschafft", text: c.title, colorHex: c.colorHex) }
    }

    func snoozeCommitment(_ id: UUID, minutes: Int) {
        guard var c = commitments.first(where: { $0.id == id }) else { return }
        c.snoozedUntil = Date.now.addingTimeInterval(Double(minutes) * 60)
        save(c)
        Haptics.play(.tap)
    }

    // MARK: Bilder

    func photo(_ id: UUID?) -> UIImage? {
        guard let id else { return nil }
        if let cached = PhotoTool.cache.object(forKey: id as NSUUID) { return cached }
        guard let data = photos.first(where: { $0.id == id })?.jpeg, let image = UIImage(data: data) else { return nil }
        PhotoTool.cache.setObject(image, forKey: id as NSUUID)
        return image
    }

    /// Entfernt ein ersetztes Bild, sobald nichts mehr darauf verweist.
    private func dropPhoto(_ id: UUID?) {
        guard let id, !countdowns.contains(where: { $0.photoID == id }), !designs.contains(where: { $0.photoID == id }), !things.contains(where: { $0.photoID == id }), settings.headerPhotoID != id else { return }
        delete(photos.filter { $0.id == id })
    }

    func save(_ countdown: Countdown, photo: StoredPhoto?) {
        let old = countdowns.first { $0.id == countdown.id }
        if let photo, photo.id == countdown.photoID { save(photo) }
        save(countdown)
        if old?.photoID != countdown.photoID { dropPhoto(old?.photoID) }
        if old == nil { router.toast = Toast(symbol: countdown.symbol, title: countdown.title, text: countdown.display(now: .now).map { $0.value == "0" ? $0.label : "Noch \($0.value) \($0.label)" } ?? "Gesichert", colorHex: countdown.colorHex) }
    }

    func setHeaderPhoto(_ photo: StoredPhoto?) {
        let old = settings.headerPhotoID
        if let photo { save(photo) }
        updateSettings { $0.headerPhotoID = photo?.id }
        if old != photo?.id { dropPhoto(old) }
    }

    func remove(_ countdown: Countdown) {
        delete(countdown)
        dropPhoto(countdown.photoID)
    }

    func save(_ thing: StoredThing, photo: StoredPhoto?) {
        let old = things.first { $0.id == thing.id }
        if let photo, photo.id == thing.photoID { save(photo) }
        save(thing.updated(from: old, on: today))
        if old?.photoID != thing.photoID { dropPhoto(old?.photoID) }
    }

    func remove(_ thing: StoredThing) {
        delete(thing)
        dropPhoto(thing.photoID)
    }

    func save(_ design: WidgetDesign, photo: StoredPhoto?) {
        let old = designs.first { $0.id == design.id }
        if let photo, photo.id == design.photoID { save(photo) }
        save(design)
        if old?.photoID != design.photoID { dropPhoto(old?.photoID) }
    }

    func remove(_ design: WidgetDesign) {
        delete(design)
        dropPhoto(design.photoID)
    }
}
