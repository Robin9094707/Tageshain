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

    @Test func bundledSoundsExist() {
        for name in ["Morgenlicht", "Waldglocke"] { #expect(Bundle.main.url(forResource: name, withExtension: "caf") != nil) }
    }
}
