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
        #expect(model.settings.dashboard == [.reminders, .progress, .countdown, .grove])
        model.updateSettings { $0.dashboard.removeAll { $0 == .grove } }
        #expect(AppModel(store: store).settings.dashboard == [.reminders, .progress, .countdown])
        var c = Countdown()
        c.title = "Urlaub"
        c.day = model.today.adding(3)
        model.save(c)
        #expect(AppModel(store: store).upcomingCountdowns.map(\.item.title) == ["Urlaub"])
    }

    @Test func bundledSoundsExist() {
        for name in ["Morgenlicht", "Waldglocke"] { #expect(Bundle.main.url(forResource: name, withExtension: "caf") != nil) }
    }
}
