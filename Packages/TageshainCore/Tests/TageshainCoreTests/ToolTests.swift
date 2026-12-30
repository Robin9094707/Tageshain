import Foundation
import Testing
@testable import TageshainCore

@Suite struct DayFlowTests {
    private func item(_ title: String, _ start: Int?, _ minutes: Int = 0, _ source: TimelineItem.Source = .event, isDone: Bool = false) -> TimelineItem {
        TimelineItem(source: source, sourceID: UUID(), title: title, symbol: "x", start: start, minutes: minutes, isDone: isDone)
    }
    private func text(_ flow: DayFlow) -> [String] {
        flow.rows.map { row in
            switch row {
            case .item(let i, let phase): "\(i.title) \(phase)"
            case .now: "jetzt"
            case .gap(let from, let minutes): "frei \(from)+\(minutes)"
            }
        }
    }

    @Test func ordersTheDayAroundNow() {
        let flow = DayFlow(items: [item("Ganztägig", nil), item("Frühstück", 420, 30), item("Tablette", 480, 0, .reminder), item("Erledigt", 700, 0, .reminder, isDone: true),
                                   item("Arbeit", 540, 120), item("Einkauf", 720, 45), item("Sport", 780, 60)], now: 600)
        #expect(flow.allDay.map(\.title) == ["Ganztägig"])
        #expect(flow.past.map(\.title) == ["Frühstück", "Erledigt"])
        // Offene Aufgabe bleibt sichtbar; 15 Minuten Pause sind keine Lücke.
        #expect(text(flow) == ["Tablette late", "Arbeit current", "frei 660+60", "Einkauf upcoming", "Sport upcoming"])
    }

    @Test func showsNowWhenNothingRunsAndCountsTheRest() {
        let flow = DayFlow(items: (0..<5).map { item("\($0)", 600 + $0 * 60, 60) }, now: 590, limit: 3)
        #expect(text(flow) == ["jetzt", "0 upcoming", "1 upcoming", "2 upcoming"] && flow.more == 2)
        #expect(Set(flow.rows.map(\.id)).count == flow.rows.count)
        #expect(text(DayFlow(items: [], now: 600)) == ["jetzt"])
    }

    /// Ein kurzer Termin innerhalb eines langen erzeugt keine falsche freie Zeit.
    @Test func overlappingItemsLeaveNoFalseGap() {
        let flow = DayFlow(items: [item("Lang", 600, 240), item("Kurz", 660, 15), item("Danach", 900, 0)], now: 610)
        #expect(text(flow) == ["Lang current", "Kurz upcoming", "frei 840+60", "Danach upcoming"])
        #expect(DayFlow.progress(item("x", 600, 60), now: 630) == 0.5 && DayFlow.progress(item("x", 600), now: 630) == 0)
    }

    /// Was nur auf einer eigenen Karte steht, fehlt in der Leiste, gilt aber nie als freie Zeit.
    @Test func itemsOnOtherCardsAreNeverFree() {
        let doctor = item("Arzt", 660, 60)
        let flow = DayFlow(items: [item("Einkauf", 900, 30)], elsewhere: [doctor], now: 600)
        #expect(text(flow) == ["jetzt", "frei 720+180", "Einkauf upcoming"] && flow.nextStart == 660 && flow.busyUntil == nil)
        let during = DayFlow(items: [item("Einkauf", 900, 30)], elsewhere: [doctor], now: 670)
        #expect(text(during) == ["jetzt", "frei 720+180", "Einkauf upcoming"] && during.busyUntil == 720 && during.nextStart == 900)
        let only = DayFlow(items: [], elsewhere: [doctor], now: 600)
        #expect(text(only) == ["jetzt"] && only.nextStart == 660)
        #expect(text(DayFlow(items: [item("Direkt", 720, 30)], elsewhere: [doctor], now: 660)) == ["jetzt", "Direkt upcoming"])
    }

    @Test func nothingAppearsTwice() {
        #expect(DashboardLayout.sourcesWithOwnCard([.timeline, .nextAlarm, .routines]) == [.alarm, .routine])
        #expect(DashboardLayout.sourcesWithOwnCard([.timeline, .nextEvent]).isEmpty)
    }

    @Test func timelineReplacesStandardOnce() {
        var s = AppSettings()
        s.dashboard = AppSettings.listDashboard + [.therapy]
        s.dashboardRevision = 4
        s.appearanceRevision = 1
        var own = s
        own.dashboard = [.grove, .nextEvent, .routines]
        s.adoptNewStandards(isNew: false)
        #expect(s.dashboard == AppSettings.standardDashboard + [.therapy])
        own.adoptNewStandards(isNew: false)
        #expect(own.dashboard == [.timeline, .grove, .routines])
        own.dashboard = [.nextEvent]
        own.adoptNewStandards(isNew: false)
        #expect(own.dashboard == [.nextEvent])
    }
}

@Suite struct LevelTests {
    private func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.01 }

    @Test func flatSurface() {
        let level = LevelAngles(gravityX: 0, y: 0, z: -1)
        #expect(level.mode == .flat && level.isLevel)
        let r = 5 * Double.pi / 180
        let tilted = LevelAngles(gravityX: sin(r), y: 0, z: -cos(r))
        #expect(near(tilted.x, 5) && near(tilted.y, 0) && near(tilted.total, 5))
        #expect(near(LevelAngles.percent(45), 100) && near(LevelAngles.percent(-1), 1.7455))
    }

    /// Hochkant, quer und auf dem Kopf zählt immer die nächste Kante.
    @Test func edgeWorksInEveryOrientation() {
        for turn in [0.0, 90, 180, 270] {
            let r = (turn + 3) * Double.pi / 180
            let a = LevelAngles(gravityX: sin(r), y: -cos(r), z: 0)
            #expect(a.mode == .edge && near(a.x, 3), "\(turn)")
        }
    }

    @Test func modeDoesNotFlicker() {
        let z = -0.75, y = -(1 - z * z).squareRoot()
        #expect(LevelAngles(gravityX: 0, y: y, z: z, previous: .flat).mode == .flat)
        #expect(LevelAngles(gravityX: 0, y: y, z: z, previous: .edge).mode == .edge)
    }

    @Test func zeroPointAppliesOnlyToItsMode() {
        let zero = LevelAngles(mode: .flat, x: 1, y: -1)
        #expect(LevelAngles(mode: .flat, x: 3, y: 0).relative(to: zero) == LevelAngles(mode: .flat, x: 2, y: 1))
        #expect(LevelAngles(mode: .edge, x: 3).relative(to: zero).x == 3)
    }

    @Test func readingKeepsItsValuesAndFindsThePlace() throws {
        var reading = LevelReading(LevelAngles(mode: .edge, x: -1.25), isRelative: true, at: Date(timeIntervalSince1970: 1_800_000_000))
        reading.latitude = 52.5005
        reading.longitude = 13.4
        #expect(try TolerantCodec.decode(LevelReading.self, from: TolerantCodec.encode(reading)) == reading)
        #expect(BackupArchive.validate(kind: "levelReading", payload: try TolerantCodec.encode(reading)))
        var home = Place(), far = Place()
        home.latitude = 52.5; home.longitude = 13.4
        far.latitude = 52.6; far.longitude = 13.4; far.radius = 1000
        #expect(abs(home.distance(latitude: 52.5005, longitude: 13.4) - 55.6) < 1)
        #expect(Place.nearest(latitude: 52.5005, longitude: 13.4, in: [far, home])?.id == home.id)
        #expect(Place.nearest(latitude: 50, longitude: 13.4, in: [far, home, Place()]) == nil)
    }
}

@Suite struct EverydayToolTests {
    @Test func counterStartsFreshEachDay() {
        let day = Day(2026, 5, 1)
        var c = TallyCounter()
        c.resetsDaily = true
        c.add(3, on: day)
        #expect(c.value(on: day) == 3 && c.value(on: day.adding(1)) == 0)
        c.add(1, on: day.adding(1))
        #expect(c.count == 1)
        c.add(-5, on: day.adding(1))
        #expect(c.count == 0)
        c.resetsDaily = false
        c.add(2, on: day.adding(1))
        #expect(c.value(on: day.adding(9)) == 2)
    }

    @Test func moneyAddsUp() {
        let bill = EverydayMath.split(cents: 10_000, tipPercent: 0, people: 3)
        #expect(bill.shares == [3334, 3333, 3333])
        let tip = EverydayMath.split(cents: 4_750, tipPercent: 10, people: 2)
        #expect(tip.total == 5225 && tip.shares.reduce(0, +) == 5225)
        #expect(EverydayMath.split(cents: 500, tipPercent: 0, people: 0).shares == [500])
        #expect(EverydayMath.discount(cents: 1_999, percent: 25) == (price: 1499, saved: 500))
    }

    @Test func comparesUnitPrices() {
        #expect(EverydayMath.compare((cents: 200, amount: 500), (cents: 300, amount: 1000)) == .second(percent: 25))
        #expect(EverydayMath.compare((cents: 100, amount: 100), (cents: 200, amount: 200)) == .same)
        #expect(EverydayMath.compare((cents: 0, amount: 100), (cents: 200, amount: 200)) == nil)
    }
}
