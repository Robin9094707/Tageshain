#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
import Testing
@testable import TageshainCore

private let work = WorkCalendar()

@Suite struct DepartureTests {
    private func plan() -> Departure {
        var d = Departure()
        d.title = "Zahnarzt"
        d.day = Day(2026, 6, 10)
        d.arrival = TimeOfDay(9)
        d.travelMinutes = 25
        d.bufferMinutes = 5
        d.steps = [.init("Duschen", minutes: 15), .init("Frühstücken", minutes: 20)]
        return d
    }

    @Test func countsBackwards() {
        let d = plan()
        let m = d.moments(on: d.day, timeZone: berlin)
        #expect(m.map { TimeOfDay($0.start, timeZone: berlin).text } == ["07:55", "08:10", "08:30", "09:00"])
        #expect(m.map(\.title) == ["Duschen", "Frühstücken", "Losgehen", "Zahnarzt"])
    }

    /// Frühe Ankunft: Die Vorbereitung beginnt am Vortag. Auch die Zeitumstellung verkürzt keinen Schritt.
    @Test func crossesMidnightAndClockChange() {
        var d = plan()
        d.arrival = TimeOfDay(0, 30)
        #expect(TimeOfDay(d.startDate(on: d.day, timeZone: berlin), timeZone: berlin).text == "23:25")
        d.day = Day(2026, 3, 29)
        d.arrival = TimeOfDay(3, 30)
        #expect(d.arrivalDate(on: d.day, timeZone: berlin).timeIntervalSince(d.startDate(on: d.day, timeZone: berlin)) == 65 * 60)
        #expect(TimeOfDay(d.startDate(on: d.day, timeZone: berlin), timeZone: berlin).text == "01:25")
    }

    @Test func slackAndCurrentStep() {
        var d = plan()
        let now = d.day.date(at: TimeOfDay(8), timeZone: berlin)
        #expect(d.slack(on: d.day, now: now, timeZone: berlin) == -5)
        #expect(d.current(on: d.day, now: now, timeZone: berlin)?.title == "Duschen")
        d.toggle(d.steps[0].id, on: d.day)
        #expect(d.slack(on: d.day, now: now, timeZone: berlin) == 10)
        #expect(d.current(on: d.day, now: now, timeZone: berlin)?.title == "Frühstücken")
        d.toggle(d.steps[1].id, on: d.day)
        #expect(d.current(on: d.day, now: now, timeZone: berlin)?.role == .leave)
        #expect(d.current(on: d.day, now: d.day.date(at: TimeOfDay(9), timeZone: berlin), timeZone: berlin) == nil)
        // Häkchen gelten nur für ihren Tag.
        #expect(!d.isChecked(d.steps[0].id, on: d.day.adding(1)))
    }

    @Test func nextDaySkipsPastArrival() {
        var d = plan()
        let after = d.day.date(at: TimeOfDay(9, 1), timeZone: berlin)
        #expect(d.nextDay(now: after, calendar: work, timeZone: berlin) == nil)
        d.recurrence = RecurrenceRule(.daily)
        #expect(d.nextDay(now: after, calendar: work, timeZone: berlin) == d.day.adding(1))
    }

    @Test func notifiesOpenStepsAndAppearsInTimeline() {
        var d = plan()
        d.toggle(d.steps[0].id, on: d.day)
        var input = NotificationInput()
        input.departures = [d]
        let now = d.day.date(at: TimeOfDay(6), timeZone: berlin)
        let planned = NotificationPlanner.plan(input, now: now, calendar: work, timeZone: berlin)
        #expect(planned.map(\.title) == ["Frühstücken", "Jetzt losgehen"])
        #expect(planned[0].body == "Losgehen um 08:30 Uhr, Zahnarzt")
        var timeline = TimelineBuilder.Input()
        timeline.departures = [d]
        let items = TimelineBuilder.items(on: d.day, timeline, calendar: work)
        #expect(items.map(\.timeText) == ["07:55–09:00"])
        #expect(TimelineBuilder.items(on: d.day.adding(1), timeline, calendar: work).isEmpty)
        d.notifies = false
        input.departures = [d]
        #expect(NotificationPlanner.plan(input, now: now, calendar: work, timeZone: berlin).isEmpty)
    }
}

@Suite struct LastTimeTests {
    @Test func learnsRhythmWithoutOutliers() {
        var t = LastTime(title: "Bettwäsche", symbol: "bed.double.fill")
        let start = Day(2026, 1, 1)
        #expect(t.rhythm == nil && t.progress(on: start) == nil)
        for offset in [28, 0, 14, 14, 128] { t.mark(start.adding(offset)) }
        #expect(t.days.count == 4)
        #expect(t.learnedRhythm == 14)
        #expect(t.progress(on: start.adding(135)) == 0.5)
        t.ownRhythm = 7
        #expect(t.progress(on: start.adding(142)) == 2)
        t.remove(start.adding(128))
        #expect(t.last == start.adding(28))
    }

    @Test func speaksPlainly() {
        #expect([0, 1, 12, 30, 90, 800].map(LastTime.ago) == ["Heute", "Gestern", "Vor 12 Tagen", "Vor 4 Wochen", "Vor 3 Monaten", "Vor 2 Jahren"])
        #expect([7, 14, 30, 91].map(LastTime.every) == ["jede Woche", "alle 14 Tage", "alle 4 Wochen", "alle 3 Monate"])
    }
}

@Suite struct StoredThingTests {
    @Test func remembersFormerPlacesAndLending() {
        let old = StoredThing(title: "Reisepass", place: "Schublade")
        var new = old
        new.place = "Tresor"
        new.lentTo = "Kim"
        let saved = new.updated(from: old, on: Day(2026, 5, 1))
        #expect(saved.formerPlaces == ["Schublade"] && saved.lentDay == Day(2026, 5, 1))
        // Bei unveränderter Person bleibt das Datum, nach der Rückgabe ist es weg.
        #expect(saved.updated(from: saved, on: Day(2026, 6, 1)).lentDay == Day(2026, 5, 1))
        var back = saved
        back.lentTo = " "
        back.place = "Schublade"
        #expect(back.updated(from: saved, on: Day(2026, 6, 1)).lentDay == nil)
        #expect(back.updated(from: saved, on: Day(2026, 6, 1)).formerPlaces == ["Tresor"])
    }

    @Test func searchFindsAllWords() {
        let t = StoredThing(title: "Schlüssel Keller", place: "Flur, blaue Dose")
        #expect(t.matches("schlussel flur") && t.matches("") && !t.matches("schlüssel küche"))
    }
}

@Suite struct EveningTests {
    private func item(_ source: TimelineItem.Source, _ start: Int?) -> TimelineItem { TimelineItem(source: source, sourceID: UUID(), title: "x", symbol: "x", start: start) }

    @Test func suggestsAlarmOnlyWhenNeeded() {
        let day = Day(2026, 5, 2)
        #expect(EveningOutlook(items: [item(.event, 8 * 60 + 32)], tomorrow: day).suggestedAlarm == TimeOfDay(7, 15))
        #expect(EveningOutlook(items: [item(.event, 510), item(.alarm, 400)], tomorrow: day).suggestedAlarm == nil)
        #expect(EveningOutlook(items: [item(.event, 510), item(.alarm, 600)], tomorrow: day).suggestedAlarm != nil)
        #expect(EveningOutlook(items: [item(.event, 14 * 60)], tomorrow: day).suggestedAlarm == nil)
        let empty = EveningOutlook(items: [item(.reminder, nil)], tomorrow: day)
        #expect(empty.first == nil && empty.count == 1 && empty.suggestedAlarm == nil)
    }
}

@Suite struct SimpleModeTests {
    /// Alte Einstellungen, Entwürfe und Countdowns ohne die neuen Felder bleiben lesbar.
    @Test func oldRecordsStayReadable() throws {
        func without(_ keys: [String], _ value: some Encodable) throws -> Data {
            var json = try JSONSerialization.jsonObject(with: TolerantCodec.encode(value)) as! [String: Any]
            keys.forEach { json[$0] = nil }
            if var look = json["appearance"] as? [String: Any] { look["launchAnimation"] = nil; json["appearance"] = look }
            return try JSONSerialization.data(withJSONObject: json)
        }
        var s = AppSettings()
        s.nickname = "Test"
        let old = try TolerantCodec.decode(AppSettings.self, from: without(["simpleMode", "eveningFrom"], s))
        #expect(old.nickname == "Test" && !old.simpleMode && old.appearance.launchAnimation && old.eveningFrom == TimeOfDay(18))
        // In der Widget-Datei stehen Listen; dort gibt es kein Auffüllen, deshalb müssen die Felder optional sein.
        #expect(try TolerantCodec.decoder().decode(WidgetDesign.self, from: without(["photoZoom", "photoFocusX"], WidgetDesign())).photoZoom == nil)
        #expect(try TolerantCodec.decoder().decode(Countdown.self, from: without(["photoZoom", "photoFocusX"], Countdown())).photoZoom == nil)
    }

    @Test func plusReplacesOnlyUntouchedQuickActions() {
        var s = AppSettings()
        s.dashboard = AppSettings.previousDashboard
        s.dashboardRevision = 3
        s.appearanceRevision = 1
        var own = s
        own.quickActions = [.timer]
        s.adoptNewStandards(isNew: false)
        #expect(s.dashboard == AppSettings.standardDashboard)
        own.adoptNewStandards(isNew: false)
        #expect(own.dashboard.contains(.quickActions) && own.quickActions == [.timer])
        // Ausgeblendetes kommt nicht zurück.
        s.dashboard.removeAll { $0 == .evening }
        s.adoptNewStandards(isNew: false)
        #expect(!s.dashboard.contains(.evening))
    }
}

@Suite struct PhotoCropTests {
    private let image = CGSize(width: 1000, height: 500), square = CGSize(width: 100, height: 100)

    /// Ohne neue Werte sieht ein Bild genauso aus wie vor dem Update.
    @Test func defaultMatchesFormerLayout() {
        #expect(PhotoCrop(y: 0.3).layout(image: image, in: square) == CGRect(x: -50, y: 0, width: 200, height: 100))
        #expect(PhotoCrop(y: 0.3).layout(image: CGSize(width: 500, height: 1000), in: square) == CGRect(x: 0, y: -30, width: 100, height: 200))
    }

    @Test func dragFollowsFingerAndStopsAtEdge() {
        let c = PhotoCrop(zoom: 2)
        let before = c.layout(image: image, in: square)
        let after = c.moved(dx: 20, dy: -10, image: image, in: square).layout(image: image, in: square)
        #expect(abs(after.minX - before.minX - 20) < 0.001 && abs(after.minY - before.minY + 10) < 0.001)
        let edge = c.moved(dx: 9999, dy: 9999, image: image, in: square).layout(image: image, in: square)
        #expect(edge.minX == 0 && edge.minY == 0)
    }

    @Test func zoomKeepsTheMiddleAndFillsTheArea() {
        let start = PhotoCrop(x: 0.7, y: 0.4, zoom: 2)
        func middle(_ c: PhotoCrop) -> Double { let r = c.layout(image: image, in: square); return (50 - r.minX) / r.width }
        let closer = start.zoomed(to: 3, image: image, in: square)
        #expect(abs(middle(start) - middle(closer)) < 0.001)
        for zoom in [0.2, 1, 9] {
            let r = start.zoomed(to: zoom, image: image, in: square).layout(image: image, in: square)
            #expect(r.minX <= 0.001 && r.minY <= 0.001 && r.maxX >= 99.999 && r.maxY >= 99.999)
        }
    }
}
