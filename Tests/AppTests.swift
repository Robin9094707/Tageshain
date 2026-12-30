import Foundation
import SwiftData
import TageshainCore
import Testing
@testable import Tageshain

@MainActor
@Suite(.serialized) struct AppTests {
    private func temporaryURL() -> URL { FileManager.default.temporaryDirectory.appending(path: "test-\(UUID())/Tageshain.store") }

    @Test func dataSurvivesRestart() throws {
        let url = temporaryURL()
        let r = Reminder(title: "Bleibt", dueDay: Day(2027, 1, 1))
        do { let store = try RecordStore(url: url); try store.save([r]); try store.save([Vacation(title: "U", start: Day(2027, 1, 1), end: Day(2027, 1, 2))]) }
        let reopened = try RecordStore(url: url)
        #expect(reopened.load(Reminder.self) == [r])
        #expect(reopened.load(Vacation.self).count == 1)
        try reopened.delete([r.id])
        #expect(try RecordStore(url: url).load(Reminder.self).isEmpty)
    }

    /// Unlesbare Datensätze dürfen nie gelöscht werden und müssen in Sicherungen landen.
    @Test func unreadableRecordsAreKept() throws {
        let store = try RecordStore(url: nil)
        let bad = StoredItem(kind: "reminder", id: UUID(), payload: Data("{\"title\":5}".utf8))
        let future = StoredItem(kind: "zukunft", id: UUID(), payload: Data("{}".utf8))
        try store.restore([bad, future], replacingExisting: false)
        #expect(store.load(Reminder.self).isEmpty)
        #expect(store.unreadable.map(\.id) == [bad.id])
        #expect(Set(store.allItems().map(\.id)) == [bad.id, future.id])
    }

    @Test func restoreRespectsExistingData() throws {
        let store = try RecordStore(url: nil)
        var r = Reminder(title: "Aktuell")
        try store.save([r])
        r.title = "Alt"
        let item = StoredItem(kind: "reminder", id: r.id, payload: try TolerantCodec.encode(r))
        try store.restore([item], replacingExisting: false)
        #expect(store.load(Reminder.self).first?.title == "Aktuell")
        try store.restore([item], replacingExisting: true)
        #expect(store.load(Reminder.self).first?.title == "Alt")
    }

    @Test func encryptionRoundTrip() throws {
        let data = Data("Synthetisch".utf8)
        let sealed = try BackupService.encrypt(data, password: "Prüfkennwort")
        #expect(BackupService.isEncrypted(sealed) && !sealed.contains(data))
        #expect(try BackupService.decrypt(sealed, password: "Prüfkennwort") == data)
        #expect(throws: BackupService.Failure.self) { try BackupService.decrypt(sealed, password: "falsch") }
    }

    @Test func modelActionsPersist() throws {
        let store = try RecordStore(url: nil)
        let model = AppModel(store: store)
        #expect(model.categories.count == 5)
        model.save(Reminder(title: "A", dueDay: model.today))
        model.complete(model.reminders[0])
        #expect(model.dueTodayReminders.isEmpty && model.completedTodayCount == 1)
        model.addShopping(ShoppingParser.parse("Milch, Brot"))
        #expect(model.shoppingLists.first?.items.count == 2)
        model.updateSettings { $0.appearance.theme = .evening }
        let again = AppModel(store: store)
        #expect(again.settings.appearance.theme == .evening && again.reminders.first?.isCompleted == true)
    }

    @Test func missingServicesDoNotCrash() async throws {
        let model = AppModel(store: try RecordStore(url: nil))
        model.save(AlarmDefinition(name: "A", time: TimeOfDay(6), schedule: .daily))
        await model.syncNow()
        #expect(model.nextAlarm() != nil)
        _ = AssistantService.modelState.text
        #expect(Bundle.main.object(forInfoDictionaryKey: "TGCriticalAlertsApproved") as? Bool == false)
    }

    @Test func assistantNeedsConfirmation() async throws {
        let model = AppModel(store: try RecordStore(url: nil))
        let assistant = AssistantService()
        await assistant.send("Erinnere mich morgen um 18 Uhr an die Wäsche", model: model)
        #expect(model.reminders.isEmpty)
        let message = try #require(assistant.messages.last)
        assistant.confirm(message.id, model: model)
        assistant.confirm(message.id, model: model)
        #expect(model.reminders.count == 1)
    }

    /// Die gemeinsame Einteilung gilt für neue und kommende Termine, eigene und vergangene bleiben unberührt.
    @Test func therapyPlanIsShared() throws {
        let store = try RecordStore(url: nil)
        let model = AppModel(store: store)
        func session(_ offset: Int, _ minutes: Int = 60) -> TherapySession { var s = TherapySession(); s.day = model.today.adding(offset); s.durationMinutes = minutes; return s }
        func minutes(_ s: TherapySession) -> [Int] { model.sessions.first { $0.id == s.id }?.segments.map(\.minutes) ?? [] }
        let first = session(1), long = session(2, 120), past = session(-3)
        var own = session(4)
        own.segments = [TherapySegment(name: "Eigenes", minutes: 60)]
        for s in [first, long, past, own] { model.saveTherapy(s) }
        #expect(minutes(first) == [10, 40, 10] && minutes(long) == [20, 80, 20])

        var changed = try #require(model.sessions.first { $0.id == first.id })
        changed.segments = TherapyLayout.movingBoundary(changed.segments, after: 0, to: 15, duration: 60)
        model.saveTherapyPlan(changed, forAll: true)
        #expect(minutes(first) == [15, 35, 10] && minutes(long) == [30, 70, 20])
        #expect(minutes(past) == [10, 40, 10] && minutes(own) == [60])
        #expect(model.followsTherapyPlan(try #require(model.sessions.first { $0.id == long.id })))
        #expect(!model.followsTherapyPlan(try #require(model.sessions.first { $0.id == own.id })))

        let new = session(5, 30)
        AppModel(store: store).saveTherapy(new)
        #expect(AppModel(store: store).sessions.first { $0.id == new.id }?.segments.map(\.minutes) == [8, 17, 5])

        changed.segments = TherapyLayout.movingBoundary(changed.segments, after: 0, to: 5, duration: 60)
        model.saveTherapyPlan(changed, forAll: false)
        #expect(minutes(first) == [5, 45, 10] && minutes(long) == [30, 70, 20])
    }

    /// Nach dem Update erscheinen neue Karten einmal; ausgeblendete kommen nicht zurück.
    @Test func newCardsAppearOnce() throws {
        let store = try RecordStore(url: nil)
        var old = AppSettings()
        old.dashboard = [.reminders, .progress]
        try store.save([old])
        let model = AppModel(store: store)
        #expect(model.settings.dashboard == [.timeline, .departure, .evening, .reminders, .progress, .countdown, .grove, .commitments, .lastTime])
        model.updateSettings { $0.dashboard.removeAll { $0 == .grove } }
        #expect(AppModel(store: store).settings.dashboard == [.timeline, .departure, .evening, .reminders, .progress, .countdown, .commitments, .lastTime])
        // Wer schon die letzte Version hatte, bekommt nur die neue Karte.
        let second = try RecordStore(url: nil)
        old.dashboard = [.reminders, .countdown]
        old.dashboardRevision = 1
        try second.save([old])
        #expect(AppModel(store: second).settings.dashboard == [.timeline, .departure, .evening, .reminders, .countdown, .commitments, .lastTime])
        var c = Countdown()
        c.title = "Urlaub"
        c.day = model.today.adding(3)
        model.save(c)
        #expect(AppModel(store: store).upcomingCountdowns.map(\.item.title) == ["Urlaub"])
    }

    /// Kontrollzentrum: Aktionen warten auf das Entsperren, der Weckerschalter wirkt ohne geöffnete App.
    @Test func controlsReachTheApp() async throws {
        let model = try openModel()
        let alarm = AlarmDefinition(name: "Früh", time: TimeOfDay(6), schedule: .workweek)
        model.save(alarm)
        await model.handle(.setAlarm(alarm.id, isOn: false))
        #expect(model.alarms.first?.isEnabled == false)
        #expect(model.makeSnapshot(showTitles: true).alarmStates.map(\.isOn) == [false])
        #expect(model.makeSnapshot(showTitles: false).alarmStates.map(\.name) == ["Wecker"])
        await model.handle(.startTimer(minutes: 5))
        #expect(model.timers.first?.phase == .running && model.timers.first?.duration == 300)
        model.updateSettings { $0.locksApp = true }
        model.lock.isUnlocked = false
        await model.handle(.open(.breathing))
        #expect(model.router.sheet == nil)
        model.lock.isUnlocked = true
        model.showPendingTarget()
        #expect(model.router.sheet?.id == Router.Sheet.breathing.id && model.router.pendingAction == nil)
    }

    /// Der einfache Modus blendet nur aus: Nach dem Zurückschalten ist alles unverändert.
    @Test func simpleModeKeepsEverything() throws {
        let store = try RecordStore(url: nil)
        let model = AppModel(store: store)
        model.updateSettings { $0.quickActions = [.timer]; $0.dashboard = [.grove, .progress] }
        var routine = Routine()
        routine.name = "Morgen"
        model.save(routine)
        let before = model.settings
        model.updateSettings { $0.simpleMode = true }
        #expect(AppModel(store: store).settings.simpleMode && AppModel(store: store).routines.count == 1)
        model.updateSettings { $0.simpleMode = false }
        #expect(model.settings == before)
    }

    /// Das Plus übernimmt den gezeigten Tag, die Schnellaktion bleibt bei heute.
    @Test func plusUsesTheShownDay() throws {
        let model = try openModel()
        let day = model.today.adding(3)
        model.router.tab = .planner
        model.router.plannerDay = day
        model.router.isAdding = true
        model.add(.event)
        guard case .event(let e) = model.router.sheet else { Issue.record("Kein Termin"); return }
        #expect(e.day == day && !model.router.isAdding)
        model.add(.alarm)
        guard case .alarm(let a) = model.router.sheet else { Issue.record("Kein Wecker"); return }
        #expect(a.onceDay == day && !a.isTemporary)
        model.router.tab = .lists
        model.add(.reminder)
        guard case .reminder(let r) = model.router.sheet else { Issue.record("Keine Erinnerung"); return }
        #expect(r.dueDay == model.today)
    }

    /// Neue Bereiche überstehen einen Neustart; Bilder von Gegenständen gelangen nie in die Widgets.
    @Test func practicalRecordsPersist() throws {
        let store = try RecordStore(url: nil)
        let model = AppModel(store: store)
        var d = model.newDeparture(on: model.today.adding(1))
        d.title = "Bahnhof"
        model.save(d)
        var t = LastTime(title: "Filter", symbol: "wind")
        t.mark(model.today)
        model.save(t)
        let photo = StoredPhoto()
        var thing = StoredThing(title: "Reisepass", place: "Schublade")
        thing.photoID = photo.id
        model.save(thing, photo: photo)
        let again = AppModel(store: store)
        #expect(again.departures.map(\.title) == ["Bahnhof"] && again.lastTimes.first?.last == model.today && again.things.first?.place == "Schublade")
        #expect(again.timeline(on: model.today.adding(1)).contains { $0.source == .departure })
        let text = String(decoding: try JSONEncoder().encode(again.makeSnapshot(showTitles: true)), as: UTF8.self)
        #expect(!text.contains("Reisepass") && !text.contains(photo.id.uuidString) && !text.contains("Filter"))
        again.remove(again.things[0])
        #expect(again.photos.isEmpty)
    }

    /// Messungen und Zähler überstehen einen Neustart und gelangen samt Ort nie in die Widgets.
    @Test func toolRecordsPersistPrivately() throws {
        let store = try RecordStore(url: nil)
        let model = AppModel(store: store)
        var reading = LevelReading(LevelAngles(mode: .flat, x: 1.2, y: -0.6), at: .now)
        reading.title = "Regalbrett"
        reading.place = "Geheimer Ort"
        reading.latitude = 52.5
        reading.longitude = 13.4
        model.save(reading)
        var counter = TallyCounter()
        counter.title = "Bahnen"
        counter.add(4, on: model.today)
        model.save(counter)
        let again = AppModel(store: store)
        #expect(again.levelReadings.map(\.title) == ["Regalbrett"] && again.levelReadings.first?.latitude == 52.5 && again.counters.first?.count == 4)
        let text = String(decoding: try JSONEncoder().encode(again.makeSnapshot(showTitles: true)), as: UTF8.self)
        #expect(!text.contains("Regalbrett") && !text.contains("Geheimer Ort") && !text.contains("Bahnen"))
    }

    /// Aufgaben mit Uhrzeit stehen in der Zeitleiste, die übrigen auf der Aufgabenkarte: keine doppelt, keine verloren.
    @Test func todayShowsEveryTaskOnce() throws {
        let model = try openModel()
        let timed = Reminder(title: "Mit Uhrzeit", dueDay: model.today, dueTime: TimeOfDay(12)), loose = Reminder(title: "Ohne", dueDay: model.today), late = Reminder(title: "Von gestern", dueDay: model.today.adding(-1), dueTime: TimeOfDay(9))
        model.save([timed, loose, late])
        #expect(model.showsDayTimeline)
        #expect(Set(model.untimedDueReminders.map(\.id)) == [loose.id, late.id])
        #expect(model.timeline(on: model.today).filter { $0.start != nil }.map(\.sourceID) == [timed.id])
    }

    /// Der Sprung führt zu Tag und Uhrzeit und bleibt im Rahmen eines Tages.
    @Test func timelineJumpCarriesTheTime() throws {
        let model = try openModel()
        let before = model.router.arrivals
        model.router.openTimeline(on: model.today.adding(1), minute: 1440)
        #expect(model.router.tab == .planner && model.router.plannerDay == model.today.adding(1) && model.router.timelineJump?.minute == 1435 && model.router.arrivals == before + 1)
    }

    /// Ein ersetztes Kopfbild verschwindet, ein noch genutztes bleibt.
    @Test func headerPhotoIsCleanedUp() throws {
        let model = try openModel()
        let first = StoredPhoto(), second = StoredPhoto()
        model.setHeaderPhoto(first)
        model.setHeaderPhoto(second)
        #expect(model.photos.map(\.id) == [second.id] && model.settings.headerPhotoID == second.id)
        var c = Countdown()
        c.photoID = second.id
        model.save(c, photo: nil)
        model.remove(c)
        #expect(model.photos.count == 1)
        model.setHeaderPhoto(nil)
        #expect(model.photos.isEmpty)
    }

    /// Die Tageszeit-Farben gelten in der App; Widgets behalten eine ruhige Farbe.
    @Test func daytimeThemeFollowsTheHour() {
        var a = AppearanceSettings()
        a.scheme = .daytime
        #expect(Theme(appearance: a, hour: 23).colorScheme == .dark && Theme(appearance: a, hour: 12).colorScheme == .light)
        #expect(Theme.palette(for: a, hour: 23) != Theme.palette(for: a, hour: 12))
        #expect(Theme.palette(for: a).accentHex == "#3E7D5A")
        a.scheme = .system
        #expect(Theme(appearance: a, hour: 23).colorScheme == nil)
    }

    private func openModel() throws -> AppModel {
        let model = AppModel(store: try RecordStore(url: nil))
        model.updateSettings { $0.hasOnboarded = true }
        return model
    }

    @Test func notificationTapShowsPreviewOrContent() throws {
        let model = try openModel()
        let r = Reminder(title: "Fenster schließen", dueDay: model.today)
        model.save(r)
        model.open(.reminder, id: r.id)
        #expect(model.router.preview?.id == r.id && model.router.sheet == nil)
        model.router.preview = nil
        model.updateSettings { $0.notificationOpensPreview = false }
        model.open(.reminder, id: r.id)
        #expect(model.router.preview == nil && model.router.tab == .lists)
        if case .reminder(let shown)? = model.router.sheet { #expect(shown.id == r.id) } else { Issue.record("Erinnerung nicht geöffnet") }
        // Ein offener Editor wird nie ersetzt.
        model.router.sheet = .grove
        model.open(.reminder, id: r.id)
        if case .grove? = model.router.sheet {} else { Issue.record("Offenes Fenster wurde ersetzt") }
        // Gelöschtes ergibt einen Hinweis statt eines leeren Fensters.
        model.open(.event, id: UUID())
        #expect(model.alertMessage != nil)
    }

    @Test func notificationTapWaitsForUnlock() throws {
        let model = try openModel()
        model.updateSettings { $0.locksApp = true }
        model.lock.isUnlocked = false
        let r = Reminder(title: "Privat", dueDay: model.today)
        model.save(r)
        model.open(.reminder, id: r.id)
        #expect(model.router.preview == nil && model.router.pendingTarget != nil)
        model.lock.isUnlocked = true
        model.showPendingTarget()
        #expect(model.router.preview?.id == r.id && model.router.pendingTarget == nil)
    }

    @Test func strictCommitmentsNeedTheApp() async throws {
        let model = try openModel()
        var simple = model.newCommitment()
        simple.title = "Lüften"
        simple.confirmation = .tap
        var strict = model.newCommitment()
        strict.title = "Duschen"
        strict.confirmation = .phrase
        model.save([simple, strict])
        await model.handle(IntentCommand.confirmCommitment(simple.id))
        await model.handle(IntentCommand.confirmCommitment(strict.id))
        #expect(model.commitments.first { $0.id == simple.id }?.entry(on: model.today)?.isDone == true)
        #expect(model.commitments.first { $0.id == strict.id }?.entry(on: model.today) == nil)
    }

    @Test func widgetContentStaysPrivate() throws {
        let model = try openModel()
        var photo = StoredPhoto()
        photo.jpeg = Data([1])
        var c = model.newCountdown()
        c.title = "Geheim"
        c.photoID = photo.id
        model.save(c, photo: photo)
        var therapy = TherapySession()
        therapy.day = model.today
        therapy.title = "Therapiestunde"
        model.save(therapy)
        #expect(model.makeSnapshot(showTitles: true).countdowns.first?.title == "Geheim")
        let hidden = model.makeSnapshot(showTitles: false)
        #expect(hidden.countdowns.first?.title != "Geheim" && hidden.countdowns.first?.photoID == nil)
        for show in [true, false] {
            let text = String(decoding: try JSONEncoder().encode(model.makeSnapshot(showTitles: show)), as: UTF8.self)
            #expect(!text.contains("Therapiestunde"))
        }
        // Ein ersetztes Bild verschwindet, ein noch genutztes bleibt.
        var d = WidgetDesign()
        d.photoID = photo.id
        model.save(d, photo: nil)
        c.photoID = nil
        model.save(c, photo: nil)
        #expect(model.photos.count == 1)
        model.remove(d)
        #expect(model.photos.isEmpty)
    }

    @Test func bundledSoundsExist() {
        for name in ["Morgenlicht", "Waldglocke"] { #expect(Bundle.main.url(forResource: name, withExtension: "caf") != nil) }
    }
}
