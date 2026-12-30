import Foundation
import Testing
@testable import TageshainCore

@Suite struct ReminderTests {
    let now = at(Day(2026, 12, 29), 12)

    @Test func completionAdvancesSeries() {
        var r = Reminder(title: "Blumen", dueDay: Day(2026, 12, 29), dueTime: TimeOfDay(9), recurrence: RecurrenceRule(.weekly, interval: 2))
        #expect(r.isOverdue(now: now, timeZone: berlin))
        r.complete(now: now, calendar: WorkCalendar(), timeZone: berlin)
        #expect(!r.isCompleted)
        #expect(r.dueDay == Day(2027, 1, 12))
        #expect(r.completedDays == [Day(2026, 12, 29)])
    }

    @Test func lateCompletionSkipsMissedDates() {
        var r = Reminder(title: "Täglich", dueDay: Day(2026, 12, 20), recurrence: RecurrenceRule(.daily))
        r.complete(now: now, calendar: WorkCalendar(), timeZone: berlin)
        #expect(r.dueDay == Day(2026, 12, 29))
    }

    @Test func singleCompletionAndReopen() {
        var r = Reminder(title: "Einmal", dueDay: Day(2026, 12, 29))
        r.complete(now: now, calendar: WorkCalendar(), timeZone: berlin)
        #expect(r.isCompleted)
        r.reopen()
        #expect(r.isActive)
    }

    @Test func groupingSearchAndTomorrow() {
        var r = Reminder(title: "Müll", dueDay: Day(2026, 12, 29))
        #expect(ReminderGrouping.section(r, now: now, timeZone: berlin) == .today)
        r.moveToTomorrow(now: now, timeZone: berlin)
        #expect(ReminderGrouping.section(r, now: now, timeZone: berlin) == .tomorrow)
        #expect(ReminderGrouping.section(Reminder(title: "x"), now: now, timeZone: berlin) == .undated)
        #expect(ReminderGrouping.matches(r, query: "mull"))
        #expect(!ReminderGrouping.matches(r, query: "Papier"))
    }
}

@Suite struct NotificationTests {
    let now = at(Day(2026, 12, 29), 12)

    @Test func noDuplicatesAndCleanRemoval() {
        var r = Reminder(title: "A", dueDay: Day(2026, 12, 30), dueTime: TimeOfDay(9))
        r.leadMinutes = [0, 0, 60]
        var input = NotificationInput()
        input.reminders = [r]
        let plan = NotificationPlanner.plan(input, now: now, calendar: WorkCalendar(), timeZone: berlin)
        #expect(plan.count == 2)
        #expect(Set(plan.map(\.id)).count == 2)
        input.reminders[0].trashedAt = now
        #expect(NotificationPlanner.plan(input, now: now, calendar: WorkCalendar(), timeZone: berlin).isEmpty)
    }

    @Test func respectsLimitAndOrder() {
        var input = NotificationInput()
        input.reminders = (0..<5).map { Reminder(title: "R\($0)", dueDay: Day(2026, 12, 30), dueTime: TimeOfDay(9 + $0), recurrence: RecurrenceRule(.daily)) }
        let plan = NotificationPlanner.plan(input, now: now, calendar: WorkCalendar(), timeZone: berlin)
        #expect(plan.count == 64)
        #expect(plan.map(\.fireDate) == plan.map(\.fireDate).sorted())
    }

    @Test func preferencesSnoozeAndEveningBefore() {
        var input = NotificationInput()
        var waste = PlannerEvent(title: "Biomüll", day: Day(2026, 12, 31), start: TimeOfDay(6), duration: 15, style: .household)
        waste.isAllDay = true
        waste.eveningBefore = true
        input.events = [waste]
        var r = Reminder(title: "S", dueDay: Day(2026, 12, 30))
        r.snoozedUntil = now.addingTimeInterval(900)
        input.reminders = [r]
        let plan = NotificationPlanner.plan(input, now: now, calendar: WorkCalendar(), timeZone: berlin)
        #expect(plan.map(\.fireDate) == [now.addingTimeInterval(900), at(Day(2026, 12, 30), 19)])
        var off = NotificationPreference()
        off.isEnabled = false
        input.preferences = ["household": off, "reminder": off]
        #expect(NotificationPlanner.plan(input, now: now, calendar: WorkCalendar(), timeZone: berlin).isEmpty)
    }

    @Test func therapyStaysDiscreet() {
        var t = TherapySession()
        t.title = "Geheimer Titel"
        t.day = Day(2026, 12, 30)
        t.leadMinutes = [60]
        var segment = TherapySegment(name: "Privates Thema", minutes: 10)
        segment.signal = .quiet
        t.segments = [segment]
        t.run = TherapyRun(segments: t.segments, duration: 20, now: now)
        var input = NotificationInput()
        input.therapy = [t]
        let plan = NotificationPlanner.plan(input, now: now, calendar: WorkCalendar(), timeZone: berlin)
        #expect(plan.count == 2)
        #expect(plan.allSatisfy { !($0.title + $0.body).contains("Geheim") && !($0.title + $0.body).contains("Privat") })
        #expect(plan[0].playsSound == false)
        // Pausiert: keine Abschnittssignale.
        input.therapy[0].run?.pause(now: now)
        #expect(NotificationPlanner.plan(input, now: now, calendar: WorkCalendar(), timeZone: berlin).count == 1)
    }
}

@Suite struct TherapyTests {
    let start = at(Day(2026, 12, 29), 17)
    var segments: [TherapySegment] { TherapyLayout.examples[0].segments }
    func after(_ minutes: Double) -> Date { start.addingTimeInterval(minutes * 60) }

    @Test func distributionNeverLosesSegments() {
        #expect(TherapyLayout.free(segments, duration: 60) == 0)
        #expect(TherapyLayout.free(segments, duration: 50) == -10)
        for duration in [3, 45, 61, 120] {
            let d = TherapyLayout.distributed(segments, duration: duration)
            #expect(TherapyLayout.total(d) == duration)
            #expect(d.map(\.id) == segments.map(\.id) || d.count == 3)
            #expect(d.allSatisfy { $0.minutes >= 1 })
        }
        let even = TherapyLayout.distributed(segments, duration: 60, evenly: true)
        #expect(even.map(\.minutes) == [20, 20, 20])
        #expect(TherapyLayout.distributed(segments, duration: 2).map(\.minutes) == [10, 40, 10])
    }

    @Test func distributionKeepsProportions() {
        #expect(TherapyLayout.distributed(segments, duration: 60).map(\.minutes) == [10, 40, 10])
        #expect(TherapyLayout.distributed(segments, duration: 120).map(\.minutes) == [20, 80, 20])
        #expect(TherapyLayout.distributed(segments, duration: 30).map(\.minutes) == [5, 20, 5])
        let uneven = [TherapySegment(minutes: 1), TherapySegment(minutes: 1), TherapySegment(minutes: 100)]
        #expect(TherapyLayout.distributed(uneven, duration: 10).map(\.minutes) == [1, 1, 8])
    }

    @Test func planFitsOtherDurations() {
        #expect(TherapyLayout.fitted(segments, from: 60, to: 90).map(\.minutes) == [15, 60, 15])
        // 60 von 120 Minuten verplant: Die Hälfte bleibt frei.
        #expect(TherapyLayout.total(TherapyLayout.fitted(segments, from: 120, to: 60)) == 30)
        #expect(TherapyLayout.isSamePlan(segments, segments.map { var s = $0; s.id = UUID(); return s }))
        #expect(!TherapyLayout.isSamePlan(segments, TherapyLayout.movingBoundary(segments, after: 0, to: 12, duration: 60)))
    }

    @Test func boundaryDrag() {
        let moved = TherapyLayout.movingBoundary(segments, after: 0, to: 20, duration: 60)
        #expect(moved.map(\.minutes) == [20, 30, 10])
        #expect(TherapyLayout.movingBoundary(segments, after: 0, to: 99, duration: 60).map(\.minutes) == [49, 1, 10])
        #expect(TherapyLayout.movingBoundary(segments, after: 2, to: 55, duration: 60).map(\.minutes) == [10, 40, 5])
    }

    @Test func runPauseAndResume() throws {
        var run = try #require(TherapyRun(segments: segments, duration: 60, now: start))
        #expect(run.position(now: after(15)).index == 1)
        run.pause(now: after(15))
        #expect(run.position(now: after(40)).totalRemaining == 45 * 60)
        #expect(run.upcomingBoundaries(now: after(40)).isEmpty)
        run.resume(now: after(40))
        #expect(run.endDate(now: after(40)) == after(85))
        #expect(run.upcomingBoundaries(now: after(40)).map(\.date) == [after(75), after(85)])
        #expect(run.isFinished(now: after(85)))
    }

    @Test func runAdjustments() throws {
        var run = try #require(TherapyRun(segments: segments, duration: 60, now: start))
        run.skip(now: after(4))
        #expect(run.position(now: after(4)).index == 1)
        #expect(run.endDate(now: after(4)) == after(54))
        run.adjust(minutes: 5, now: after(10))
        #expect(run.endDate(now: after(10)) == after(59))
        run.adjust(minutes: -500, now: after(10))
        #expect(run.position(now: after(10)).segmentRemaining == 1)
        run.back(now: after(10))
        let p = run.position(now: after(10))
        #expect(p.index == 0 && p.segmentRemaining == 600)
        #expect(p.totalRemaining == 3600)
    }

    @Test func freeTimeBecomesSegment() throws {
        let run = try #require(TherapyRun(segments: segments, duration: 75, now: start))
        #expect(run.segments.last?.name == "Freie Zeit")
        #expect(run.total == 75 * 60)
        #expect(TherapyRun(segments: [], duration: 0, now: start) == nil)
        // Überbuchte Pläne laufen ungekürzt.
        #expect(try #require(TherapyRun(segments: segments, duration: 30, now: start)).total == 3600)
    }
}

@Suite struct TimerTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func survivesRestart() throws {
        var t = TimerItem(name: "Tee", duration: 300)
        t.start(now: now)
        let data = try TolerantCodec.encode(t)
        var restored = try TolerantCodec.decode(TimerItem.self, from: data)
        #expect(abs(restored.remaining(now: now.addingTimeInterval(100)) - 200) < 0.001)
        let early = restored.settle(now: now.addingTimeInterval(299))
        let late = restored.settle(now: now.addingTimeInterval(500))
        #expect(!early && late)
        #expect(restored.phase == .finished)
    }

    @Test func pauseResumeAdd() {
        var t = TimerItem(name: "Tee", duration: 300)
        t.start(now: now)
        t.pause(now: now.addingTimeInterval(100))
        #expect(t.remaining(now: now.addingTimeInterval(9999)) == 200)
        t.add(60, now: now)
        t.resume(now: now.addingTimeInterval(1000))
        #expect(t.endDate == now.addingTimeInterval(1260))
        t.reset()
        #expect(t.remaining(now: now) == 300)
    }

    @Test func stopwatchLaps() {
        var s = Stopwatch()
        s.start(now: now)
        s.lap(now: now.addingTimeInterval(10))
        s.lap(now: now.addingTimeInterval(25))
        s.stop(now: now.addingTimeInterval(30))
        #expect(s.lapDurations == [10, 15])
        s.start(now: now.addingTimeInterval(100))
        #expect(s.elapsed(now: now.addingTimeInterval(105)) == 35)
    }
}

@Suite struct PlannerTests {
    let day = Day(2026, 12, 29)

    @Test func conflictsSlotsColumns() {
        let a = PlannerEvent(title: "A", day: day, start: TimeOfDay(9), duration: 60)
        let b = PlannerEvent(title: "B", day: day, start: TimeOfDay(9, 30), duration: 60)
        let c = PlannerEvent(title: "C", day: day, start: TimeOfDay(10, 30), duration: 30)
        #expect(PlannerLogic.conflicts([a, b, c]) == [a.id, b.id])
        #expect(PlannerLogic.conflicts([b, c], buffer: 10) == [b.id, c.id])
        #expect(PlannerLogic.freeSlots([a, b, c], from: 480, to: 720).map(\.text) == ["08:00–09:00", "11:00–12:00"])
        let columns = PlannerLogic.columns([a, b, c])
        #expect(columns[a.id]?.count == 2)
        #expect(columns[c.id]?.count == 1)
    }

    @Test func templatesAndDuplication() {
        var weekly = PlannerEvent(title: "Sport", day: day, start: TimeOfDay(18), duration: 60)
        weekly.recurrence = RecurrenceRule(.weekly)
        let copies = PlannerLogic.duplicate(day: day.adding(7), to: day.adding(8), events: [weekly], calendar: WorkCalendar())
        #expect(copies.count == 1)
        #expect(copies[0].id != weekly.id && !copies[0].recurrence.repeats)
        let t = DayTemplate.make(name: "Woche", isWeek: true, from: day.startOfWeek, events: [weekly], calendar: WorkCalendar())
        #expect(t.instantiate(from: Day(2027, 2, 1)).map(\.day) == [Day(2027, 2, 2)])
        let (series, single) = weekly.detachingOccurrence(on: day.adding(7))
        #expect(!series.occurs(on: day.adding(7), calendar: WorkCalendar()))
        #expect(single.occurs(on: day.adding(7), calendar: WorkCalendar()))
    }

    @Test func routineSuspension() {
        var r = Routine.suggestions[0]
        r.startDay = day
        r.pausesOnVacation = true
        let c = WorkCalendar(settings: WorkSettings(), vacations: [Vacation(title: "U", start: day.adding(1), end: day.adding(2))])
        #expect(r.isDue(on: day, calendar: c))
        #expect(!r.isDue(on: day.adding(1), calendar: c))
        #expect(r.isDue(on: day.adding(3), calendar: c))
        r.suspendedUntil = day.adding(3)
        #expect(!r.isDue(on: day.adding(3), calendar: c))
    }
}

@Suite struct ShoppingTests {
    @Test func parsesMultipleItems() {
        let items = ShoppingParser.parse("Milch, Brot, 2 Äpfel und 6 Eier")
        #expect(items.map(\.name) == ["Milch", "Brot", "Äpfel", "Eier"])
        #expect(items.map(\.quantity) == [1, 1, 2, 6])
        #expect(items.map(\.category) == [.chilled, .bakery, .produce, .chilled])
        let more = ShoppingParser.parse("1,5 kg Kartoffeln; 500g Mehl\n- 3 Flaschen Wasser, zwei Gurken")
        #expect(more.map(\.quantityText) == ["1,5 kg", "500 g", "3 Flaschen", "2 ×"])
        #expect(ShoppingParser.parse(" , ;").isEmpty)
        #expect(ShoppingParser.category(for: "Steak") == .other)
        #expect(ShoppingParser.category(for: "Kräutertee") == .drinks)
    }

    @Test func totalsAndExport() {
        var list = ShoppingList(name: "Test")
        list.items = ShoppingParser.parse("Milch, Brot")
        list.items[0].estimatedCents = 129
        list.items[0].isDone = true
        list.items[1].estimatedCents = 299
        list.items[1].name = "=SUMME(A1)"
        #expect(list.estimatedTotal == 428)
        #expect(list.spentTotal == 129)
        #expect(list.progress == 0.5)
        #expect(list.exportCSV.contains("\"'=SUMME(A1)\""))
        #expect(list.exportText.hasPrefix("Test\n[x] Milch"))
    }
}

@Suite struct LocationTests {
    @Test func filtersAndCooldown() {
        var rule = LocationRule()
        rule.usesTimeWindow = true
        rule.windowStart = TimeOfDay(22)
        rule.windowEnd = TimeOfDay(2)
        rule.weekdays = [2]
        // Mittwoch 01:00 zählt noch zum Dienstagsfenster.
        #expect(rule.shouldTrigger(event: .enter, now: at(Day(2026, 12, 30), 1), timeZone: berlin))
        #expect(!rule.shouldTrigger(event: .enter, now: at(Day(2026, 12, 30), 23), timeZone: berlin))
        #expect(!rule.shouldTrigger(event: .exit, now: at(Day(2026, 12, 30), 1), timeZone: berlin))
        rule.lastTriggered = at(Day(2026, 12, 30), 0, 50)
        #expect(!rule.shouldTrigger(event: .enter, now: at(Day(2026, 12, 30), 1), timeZone: berlin))
        rule.repeats = false
        rule.lastTriggered = at(Day(2026, 1, 1), 0)
        #expect(!rule.shouldTrigger(event: .enter, now: at(Day(2026, 12, 30), 1), timeZone: berlin))
    }

    @Test func selectsAtMostTwentyByPriority() {
        var place = Place()
        place.latitude = 50
        place.longitude = 7
        let rules = (0..<30).map { i in
            var r = LocationRule()
            r.placeID = place.id
            r.priority = i == 29 ? .high : .low
            return r
        }
        let chosen = RegionPriority.select(rules, places: [place])
        #expect(chosen.count == 20)
        #expect(chosen.first?.id == rules[29].id)
        #expect(RegionPriority.select(rules, places: [Place()]).isEmpty)
    }
}

@Suite struct AssistantTests {
    let now = at(Day(2026, 12, 29), 12)
    func parse(_ s: String) -> AssistantIntent { GermanCommandParser.parse(s, now: now, timeZone: berlin) }

    @Test func queries() {
        #expect(parse("Was steht heute noch an?") == .query(.today))
        #expect(parse("Welche Erinnerungen habe ich morgen?") == .query(.day(Day(2026, 12, 30))))
        #expect(parse("Wann klingelt mein nächster Wecker?") == .query(.nextAlarm))
        #expect(parse("Wann habe ich meine nächste Therapie?") == .query(.nextTherapy))
        #expect(parse("Welche freien Zeitfenster habe ich heute?") == .query(.freeSlots(Day(2026, 12, 29))))
        #expect(parse("Bla bla") == .unknown)
    }

    @Test func reminders() {
        #expect(parse("Erinnere mich morgen um 18 Uhr daran, Blumen zu gießen")
            == .action(.createReminder(title: "Blumen zu gießen", day: Day(2026, 12, 30), time: TimeOfDay(18))))
        #expect(parse("Erstelle morgen um 18 Uhr eine Erinnerung")
            == .action(.createReminder(title: "Erinnerung", day: Day(2026, 12, 30), time: TimeOfDay(18))))
    }

    @Test func alarms() throws {
        guard case .action(.createAlarm(let a)) = parse("Stelle montags bis freitags um 6 Uhr einen Wecker, außer an Feiertagen.") else {
            Issue.record("kein Wecker erkannt")
            return
        }
        #expect(a.schedule == .workweek && a.time == TimeOfDay(6) && a.skipsHolidays && !a.pausesOnVacation)
        guard case .action(.createAlarm(let b)) = parse("Weck mich um halb 7") else {
            Issue.record("kein Wecker erkannt")
            return
        }
        #expect(b.time == TimeOfDay(6, 30) && b.onceDay == Day(2026, 12, 30))
    }

    @Test func otherActions() {
        #expect(parse("Starte einen 20-Minuten-Timer") == .action(.startTimer(name: "Timer", minutes: 20)))
        #expect(parse("Timer für eine Stunde und 15 Minuten") == .action(.startTimer(name: "Timer", minutes: 75)))
        guard case .action(.addShopping(let items)) = parse("Erstelle eine Einkaufsliste mit Brot, Milch und Eiern.") else {
            Issue.record("keine Artikel erkannt")
            return
        }
        #expect(items.map(\.name) == ["Brot", "Milch", "Eiern"])
        guard case .action(.addShopping(let one)) = parse("Setze Hafermilch auf die Einkaufsliste") else {
            Issue.record("kein Artikel erkannt")
            return
        }
        #expect(one.map(\.name) == ["Hafermilch"])
        #expect(parse("Plane meine nächste Therapiestunde in drei Abschnitte") == .action(.planTherapy(segments: 3)))
        guard case .action(.createRoutine(let r)) = parse("Plane mir eine Morgenroutine") else {
            Issue.record("keine Routine erkannt")
            return
        }
        #expect(r.name == "Morgenroutine")
    }
}

@Suite struct MomentTests {
    @Test func countdownFindsNextDay() {
        var c = Countdown()
        c.day = Day(2024, 2, 29)
        #expect(c.next(from: Day(2024, 2, 29)) == Day(2024, 2, 29))
        #expect(c.next(from: Day(2024, 3, 1)) == nil)
        c.repeatsYearly = true
        #expect(c.next(from: Day(2024, 3, 1)) == Day(2025, 2, 28))
        #expect(c.next(from: Day(2027, 12, 31)) == Day(2028, 2, 29))
        // Ein künftiges Startdatum wird nicht vorgezogen.
        c.day = Day(2030, 5, 1)
        #expect(c.next(from: Day(2026, 1, 1)) == Day(2030, 5, 1))
    }

    @Test func breathingFollowsPhases() {
        let box = BreathPattern.all[1]
        #expect(box.cycle == 16)
        #expect(box.moment(at: 0).step == .inhale && box.moment(at: 0).remaining == 4 && box.moment(at: 0).fullness == 0)
        #expect(box.moment(at: 5).step == .hold && box.moment(at: 5).fullness == 1)
        #expect(box.moment(at: 11.5).step == .exhale && box.moment(at: 11.5).remaining == 1)
        #expect(box.moment(at: 17).step == .inhale && box.moment(at: 17).index == 4)
        for p in BreathPattern.all { #expect(p.length(minutes: 2).truncatingRemainder(dividingBy: p.cycle) == 0) }
    }

    @Test func groveCountsOnlyThisWeek() {
        let day = Day(2026, 12, 30)
        var a = Reminder(title: "A")
        a.completedDays = [Day(2026, 12, 27), Day(2026, 12, 28), Day(2026, 12, 30)]
        var trashed = a
        trashed.trashedAt = Date(timeIntervalSince1970: 0)
        var log = RoutineLog()
        log.day = Day(2027, 1, 3)
        log.doneSteps = 2
        let week = GroveWeek(containing: day, reminders: [a, trashed], logs: [log, RoutineLog()])
        #expect(week.start == Day(2026, 12, 28))
        #expect(week.counts == [1, 0, 1, 0, 0, 0, 1] && week.total == 3)
    }
}

@Suite struct CommitmentTests {
    let berlin = TimeZone(identifier: "Europe/Berlin")!
    let monday = Day(2026, 12, 28)

    private func shower() -> Commitment {
        var c = Commitment()
        c.title = "Duschen"
        c.startDay = monday
        c.recurrence = RecurrenceRule(.weekly, weekdays: [1, 3, 5])
        c.time = TimeOfDay(18)
        c.repeats = 2
        return c
    }

    private func fires(_ c: Commitment, at time: TimeOfDay, on day: Day) -> [PlannedNotification] {
        var input = NotificationInput()
        input.commitments = [c]
        return NotificationPlanner.plan(input, now: day.date(at: time, timeZone: berlin), calendar: WorkCalendar(), timeZone: berlin)
    }

    @Test func asksUntilAnswered() {
        var c = shower()
        let first = day(monday, fires(c, at: TimeOfDay(12), on: monday))
        #expect(first.map { TimeOfDay($0.fireDate, timeZone: berlin).text } == ["18:00", "18:30", "19:00"])
        #expect(first.allSatisfy { $0.needsApp })
        c.answer(on: monday, isDone: true, now: Date(timeIntervalSince1970: 0))
        #expect(day(monday, fires(c, at: TimeOfDay(12), on: monday)).isEmpty)
        #expect(!fires(c, at: TimeOfDay(12), on: monday).isEmpty)
        c.answer(on: monday, isDone: false, now: Date(timeIntervalSince1970: 0))
        #expect(c.entries.count == 1 && c.state(on: monday, calendar: WorkCalendar()) == .skipped)
    }

    private func day(_ d: Day, _ list: [PlannedNotification]) -> [PlannedNotification] { list.filter { Day($0.fireDate, timeZone: berlin) == d } }

    @Test func snoozeReplacesEarlierQuestions() {
        var c = shower()
        c.snoozedUntil = monday.date(at: TimeOfDay(18, 45), timeZone: berlin)
        #expect(day(monday, fires(c, at: TimeOfDay(18, 10), on: monday)).map { TimeOfDay($0.fireDate, timeZone: berlin).text } == ["18:45", "19:00"])
    }

    @Test func neverAsksPastMidnightAndRespectsPause() {
        var c = shower()
        c.time = TimeOfDay(23, 30)
        #expect(c.askMinutes == [1410])
        c.isPaused = true
        #expect(fires(c, at: TimeOfDay(12), on: monday).isEmpty)
    }

    @Test func tallyIgnoresOpenToday() {
        var c = shower()
        c.answer(on: monday, isDone: true, now: Date(timeIntervalSince1970: 0))
        let wednesday = Day(2026, 12, 30)
        let t = c.tally(in: monday...wednesday, today: wednesday, calendar: WorkCalendar())
        #expect(t.done == 1 && t.due == 1)
        #expect(GroveWeek(containing: monday, reminders: [], logs: [], commitments: [c]).total == 1)
    }

    @Test func countdownUnits() {
        var c = Countdown()
        c.day = Day(2027, 1, 14)
        let now = monday.date(at: TimeOfDay(12), timeZone: berlin)
        func text(_ c: Countdown) -> String { c.display(now: now, timeZone: berlin).map { "\($0.value) \($0.label)" } ?? "" }
        #expect(text(c) == "17 Tage")
        c.unit = .weeks
        #expect(text(c) == "2 Wochen, 3 Tage")
        c.unit = .hours
        c.time = TimeOfDay(18)
        #expect(text(c) == "17 Tage, 6 Std.")
        c.day = monday
        #expect(text(c) == "6 Stunden")
        c.startDay = Day(2026, 12, 18)
        c.day = Day(2027, 1, 7)
        #expect(c.progress(on: monday) == 0.5)
    }

    @Test func timelineCollectsEverything() {
        var input = TimelineBuilder.Input()
        input.events = [PlannerEvent(title: "Arbeit", day: monday, start: TimeOfDay(17), duration: 90)]
        input.reminders = [Reminder(title: "Brief", dueDay: monday), Reminder(title: "Anruf", dueDay: monday, dueTime: TimeOfDay(9), recurrence: RecurrenceRule(.daily))]
        input.alarms = [AlarmDefinition(name: "Wecker", time: TimeOfDay(7), schedule: .daily)]
        input.commitments = [shower()]
        let items = TimelineBuilder.items(on: monday, input, calendar: WorkCalendar())
        #expect(items.map(\.title) == ["Brief", "Wecker", "Anruf", "Arbeit", "Duschen"])
        #expect(items.last?.timeText == "18:00")
        let columns = TimelineBuilder.columns(items)
        #expect(columns[items[3].id]?.count == 2 && columns[items[4].id]?.column == 1 && columns[items[1].id]?.count == 1)
        #expect(TimelineBuilder.items(on: monday.adding(1), input, calendar: WorkCalendar()).map(\.title) == ["Wecker", "Anruf"])
    }
}

@Suite struct DaytimeTests {
    private func luminance(_ hex: String) -> Double {
        let c = DaytimePalette.channels(hex).map { v -> Double in let x = v / 255; return x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
    }

    /// Zu jeder Viertelstunde bleiben weiße Schrift auf dem Akzent sowie Text auf hellem und dunklem Grund gut lesbar.
    @Test func everyHourIsReadable() {
        for step in 0..<96 {
            let c = DaytimePalette.colors(hour: Double(step) / 4)
            #expect(1.05 / (luminance(c.accent) + 0.05) >= 4, "Akzent um \(Double(step) / 4) Uhr: \(c.accent)")
            #expect(c.light.allSatisfy { luminance($0) > 0.7 } && c.dark.allSatisfy { luminance($0) < 0.03 })
        }
    }

    @Test func blendsWithoutJumps() {
        #expect(DaytimePalette.colors(hour: 24) == DaytimePalette.colors(hour: 0))
        #expect(DaytimePalette.colors(hour: 25) == DaytimePalette.colors(hour: 1) && DaytimePalette.colors(hour: -1) == DaytimePalette.colors(hour: 23))
        #expect(DaytimePalette.colors(hour: 13).accent == "#3E7D5A")
        #expect(DaytimePalette.colors(hour: 23, movesAccent: false).accent == "#3E7D5A")
        #expect(DaytimePalette.colors(hour: 23, strength: 0) == DaytimePalette.day)
        #expect(DaytimePalette.mix("#000000", "#FFFFFF", 0.5) == "#808080")
    }

    @Test func darkHoursCrossMidnight() {
        let from = TimeOfDay(20), until = TimeOfDay(7)
        #expect([(19, false), (20, true), (0, true), (6, true), (7, false)].allSatisfy { DaytimePalette.isDark(at: TimeOfDay($0.0), from: from, until: until) == $0.1 })
        #expect(!DaytimePalette.isDark(at: TimeOfDay(3), from: from, until: from))
    }
}

@Suite struct DashboardLayoutTests {
    @Test func halvesShareARow() {
        let rows = DashboardLayout.rows([.progress, .nextAlarm, .countdown, .grove, .reminders, .shopping], compact: [.nextAlarm, .countdown, .grove, .shopping])
        #expect(rows == [[.progress], [.nextAlarm, .countdown], [.grove], [.reminders], [.shopping]])
    }

    /// Verschoben wird an der sichtbaren Nachbarkarte vorbei, auch wenn dazwischen etwas verborgen ist.
    @Test func movesPastHiddenCards() {
        let cards: [DashboardCard] = [.progress, .timers, .reminders]
        #expect(DashboardLayout.moved(.progress, by: 1, in: cards, visible: [.progress, .reminders]) == [.timers, .reminders, .progress])
        #expect(DashboardLayout.moved(.progress, by: -1, in: cards, visible: [.progress, .reminders]) == cards)
    }

    @Test func updatesRespectOwnChoices() {
        var untouched = AppSettings()
        untouched.dashboard = AppSettings.formerDashboard
        untouched.dashboardRevision = 2
        untouched.appearance.theme = .original
        untouched.adoptNewStandards(isNew: false)
        #expect(untouched.dashboard == AppSettings.standardDashboard && untouched.compactCards == AppSettings.standardCompact && untouched.appearance.theme == .daytime)
        // Danach gilt jede eigene Wahl, auch die Rückkehr zum früheren Design.
        untouched.appearance.theme = .original
        untouched.adoptNewStandards(isNew: false)
        #expect(untouched.appearance.theme == .original)
        var own = AppSettings()
        own.dashboard = [.reminders, .commitments]
        own.dashboardRevision = 2
        own.appearance.theme = .evening
        own.adoptNewStandards(isNew: false)
        #expect(own.dashboard == [.timeline, .departure, .evening, .reminders, .commitments, .lastTime] && own.compactCards.isEmpty && own.appearance.theme == .evening)
    }

    @Test func templatesKeepTheirIdentity() {
        #expect(Set(WidgetDesign.templates.map(\.id)).count == WidgetDesign.templates.count)
        #expect(WidgetDesign.templates[0].id.uuidString == "7A6E0000-0000-4000-8000-000000000110")
    }
}
