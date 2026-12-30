import Foundation
import Testing
@testable import TageshainCore

@Suite struct BackupTests {
    func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")))
    }

    /// Daten aus Version 1 mit fehlenden Feldern müssen dauerhaft lesbar bleiben.
    @Test func versionOneFixtureStaysReadable() throws {
        let items = try BackupArchive.decode(fixture("backup-v1"))
        #expect(items.count == 7)
        let r = try TolerantCodec.decode(Reminder.self, from: items[0].payload)
        #expect(r.title == "Synthetische Aufgabe" && r.dueTime == TimeOfDay(18) && r.leadMinutes == [0])
        let a = try TolerantCodec.decode(AlarmDefinition.self, from: items[1].payload)
        #expect(a.skipsHolidays && a.schedule == .workweek && a.snoozeMinutes == 9)
        let t = try TolerantCodec.decode(TherapySession.self, from: items[2].payload)
        #expect(t.segments.first?.name == "Ankommen")
        let s = try TolerantCodec.decode(AppSettings.self, from: items[5].payload)
        #expect(s.appearance.theme == .evening && s.appearance.haptics && s.work.state == .by && s.work.workWeekdays == Set(1...5))
    }

    @Test func roundTripAndPreview() throws {
        let r = Reminder(title: "A", dueDay: Day(2026, 1, 1))
        let item = StoredItem(kind: "reminder", id: r.id, payload: try TolerantCodec.encode(r))
        let data = try BackupArchive.encode([item], appVersion: "1.0.0", now: Date(timeIntervalSince1970: 0))
        let back = try BackupArchive.decode(data)
        #expect(try TolerantCodec.decode(Reminder.self, from: back[0].payload) == r)
        #expect(BackupArchive.preview(back, existing: []).newCount == 1)
        #expect(BackupArchive.preview(back, existing: [item]).identical == 1)
        var changed = r
        changed.title = "B"
        let old = StoredItem(kind: "reminder", id: r.id, payload: try TolerantCodec.encode(changed))
        #expect(BackupArchive.preview(back, existing: [old]).conflictCount == 1)
    }

    @Test func rejectsForeignFiles() throws {
        #expect(throws: BackupArchive.Failure.notABackup) { try BackupArchive.decode(Data("{}".utf8)) }
        #expect(throws: BackupArchive.Failure.newerVersion(99)) {
            try BackupArchive.decode(Data(#"{"format":"tageshain-backup","version":99,"records":[]}"#.utf8))
        }
        let bad = #"{"format":"tageshain-backup","version":1,"records":[{"kind":"reminder","id":"11111111-1111-4111-8111-111111111111","data":{"title":5}}]}"#
        #expect(throws: BackupArchive.Failure.damaged) { try BackupArchive.decode(Data(bad.utf8)) }
    }

    /// Optionale Felder müssen im Prototyp `nil` sein, sonst kehren gelöschte Werte zurück.
    @Test func prototypesHaveNoOptionalDefaults() {
        let prototypes: [Any] = [AppSettings(), ItemCategory(), Reminder(), AlarmDefinition(), TimerItem(), PlannerEvent(), DayTemplate(),
                                 Routine(), RoutineLog(), TherapySession(), TherapyTemplate(), MoodEntry(), ShoppingList(), Vacation(),
                                 Place(), LocationRule(), AlarmHistoryEntry(), Countdown(), Commitment(), StoredPhoto(), WidgetDesign(), Departure(), LastTime(), StoredThing(), LevelReading(), TallyCounter()]
        #expect(prototypes.count == RecordKind.allCases.count)
        func check(_ value: Any, _ path: String) {
            for child in Mirror(reflecting: value).children {
                let m = Mirror(reflecting: child.value)
                let name = path + "." + (child.label ?? "?")
                if m.displayStyle == .optional { #expect(m.children.isEmpty, "\(name) hat einen Standardwert") }
                if m.displayStyle == .struct { check(child.value, name) }
            }
        }
        prototypes.forEach { check($0, "\(type(of: $0))") }
    }

    @Test func icsRoundTrip() {
        var e = PlannerEvent(title: "Zahnarzt; wichtig, bitte", day: Day(2026, 1, 5), start: TimeOfDay(23), duration: 120)
        e.recurrence = RecurrenceRule(.weekly, interval: 2, weekdays: [1, 3], endDay: Day(2026, 6, 1), exceptions: [Day(2026, 1, 19)])
        e.notes = "Zeile 1\nZeile 2 mit einem ziemlich langen Text, der sicher über fünfundsiebzig Zeichen hinausgeht."
        var allDay = PlannerEvent(title: "Messe", day: Day(2026, 3, 1), start: TimeOfDay(0), duration: 0)
        allDay.isAllDay = true
        allDay.endDay = Day(2026, 3, 3)
        let result = ICSCalendar.importEvents(ICSCalendar.export([e, allDay], now: Date(timeIntervalSince1970: 0)), timeZone: berlin)
        #expect(result.events.count == 2 && result.simplified.isEmpty)
        #expect(result.events[0].title == e.title && result.events[0].notes == e.notes)
        #expect(result.events[0].recurrence == e.recurrence)
        #expect(result.events[0].durationMinutes == 120)
        #expect(result.events[1].endDay == Day(2026, 3, 3) && result.events[1].isAllDay)
    }

    @Test func icsImportHandlesZonesAndCounts() {
        let ics = """
        BEGIN:VCALENDAR
        BEGIN:VEVENT
        UID:abfall-1
        DTSTART;VALUE=DATE:20260105
        RRULE:FREQ=WEEKLY;COUNT=3
        SUMMARY:Restmüll
        BEGIN:VALARM
        DESCRIPTION:Nicht übernehmen
        END:VALARM
        END:VEVENT
        BEGIN:VEVENT
        DTSTART:20260701T100000Z
        DTEND:20260701T113000Z
        SUMMARY:Sommer
        RRULE:FREQ=HOURLY
        END:VEVENT
        BEGIN:VEVENT
        SUMMARY:Ohne Datum
        END:VEVENT
        END:VCALENDAR
        """
        let r = ICSCalendar.importEvents(ics, timeZone: berlin)
        #expect(r.events.count == 2 && r.skipped == 1)
        #expect(r.events[0].notes.isEmpty && r.events[0].recurrence.endDay == Day(2026, 1, 19))
        #expect(r.events[1].start == TimeOfDay(12) && r.events[1].durationMinutes == 90)
        #expect(r.simplified == ["Sommer"])
    }
}
