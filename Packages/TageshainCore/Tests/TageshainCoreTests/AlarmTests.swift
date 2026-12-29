import Foundation
import Testing
@testable import TageshainCore

@Suite struct AlarmTests {
    let now = at(Day(2026, 12, 21), 12) // Montag
    func calendar(_ vacations: [Vacation] = []) -> WorkCalendar { WorkCalendar(settings: WorkSettings(), vacations: vacations) }

    @Test func holidayAndVacationExceptions() {
        var a = AlarmDefinition(name: "Arbeit", time: TimeOfDay(6), schedule: .workweek)
        a.skipsHolidays = true
        a.pausesOnVacation = true
        let c = calendar([Vacation(title: "Urlaub", start: Day(2026, 12, 28), end: Day(2027, 1, 10))])
        #expect(AlarmPlanner.decision(a, on: Day(2026, 12, 25), calendar: c) == .suppressed("Gesetzlicher Feiertag: 1. Weihnachtstag"))
        #expect(AlarmPlanner.explanation(a, on: Day(2026, 12, 28), calendar: c) == "Klingelt nicht – Pausiert bis 10. Januar – Urlaub")
        // Nach dem Urlaub geht es automatisch weiter.
        #expect(AlarmPlanner.nextFire(a, after: at(Day(2026, 12, 24), 12), calendar: c, timeZone: berlin)?.day == Day(2027, 1, 11))
        a.ringOnHolidays = [.ersterWeihnachtstag]
        #expect(AlarmPlanner.decision(a, on: Day(2026, 12, 25), calendar: c) == .rings(TimeOfDay(6)))
    }

    @Test func timeOffDoesNotAffectVacationRule() {
        var a = AlarmDefinition(name: "Privat", time: TimeOfDay(9), schedule: .daily)
        let c = calendar([Vacation(title: "Auszeit", start: Day(2026, 12, 22), end: Day(2026, 12, 23), kind: .timeOff)])
        a.pausesOnVacation = true
        #expect(AlarmPlanner.decision(a, on: Day(2026, 12, 22), calendar: c) == .rings(TimeOfDay(9)))
        a.pausesOnTimeOff = true
        #expect(AlarmPlanner.decision(a, on: Day(2026, 12, 22), calendar: c) == .suppressed("Pausiert bis 23. Dezember – Auszeit"))
    }

    @Test func skipSingleOccurrence() {
        var a = AlarmDefinition(name: "A", time: TimeOfDay(6), schedule: .daily)
        a.skippedDays = [Day(2026, 12, 22)]
        #expect(AlarmPlanner.nextFire(a, after: now, calendar: calendar(), timeZone: berlin)?.day == Day(2026, 12, 23))
        // Sobald der übersprungene Tag vorbei ist, gilt wieder das native Wochenschema.
        #expect(AlarmPlanner.nativeWeekdays(a, today: Day(2026, 12, 21)) == nil)
        #expect(AlarmPlanner.nativeWeekdays(a, today: Day(2026, 12, 23)) == Set(1...7))
    }

    @Test func irregularSchedules() {
        var a = AlarmDefinition(name: "AB", time: TimeOfDay(5), schedule: .abWeeks)
        a.anchorDay = Day(2026, 12, 23)
        a.weekdays = [1]
        a.weekBWeekdays = [2]
        a.weekBTime = TimeOfDay(13)
        #expect(AlarmPlanner.decision(a, on: Day(2026, 12, 21), calendar: calendar()) == .rings(TimeOfDay(5)))
        #expect(AlarmPlanner.decision(a, on: Day(2026, 12, 28), calendar: calendar()) == .notScheduled)
        #expect(AlarmPlanner.decision(a, on: Day(2026, 12, 29), calendar: calendar()) == .rings(TimeOfDay(13)))

        a.schedule = .interval
        a.intervalDays = 3
        #expect(AlarmPlanner.decision(a, on: Day(2026, 12, 26), calendar: calendar()) == .rings(TimeOfDay(5)))
        #expect(AlarmPlanner.decision(a, on: Day(2026, 12, 20), calendar: calendar()) == .notScheduled)

        a.schedule = .dates
        a.dateTimes = ["2028-03-01": TimeOfDay(4, 30)]
        #expect(AlarmPlanner.nextFire(a, after: now, calendar: calendar(), timeZone: berlin)?.day == Day(2028, 3, 1))

        a.schedule = .weekdays
        a.weekdays = [1, 2]
        a.weekdayTimes = ["2": TimeOfDay(8)]
        #expect(AlarmPlanner.decision(a, on: Day(2026, 12, 22), calendar: calendar()) == .rings(TimeOfDay(8)))
    }

    @Test func shiftAlarms() {
        let early = Shift(name: "Früh")
        var s = WorkSettings()
        s.shiftPlan.isEnabled = true
        s.shiftPlan.shifts = [early]
        s.shiftPlan.cycle = [early.id.uuidString, ""]
        s.shiftPlan.anchorDay = Day(2026, 12, 21)
        var a = AlarmDefinition(name: "Schicht", schedule: .shifts)
        a.shiftTimes = [early.id.uuidString: TimeOfDay(4)]
        let c = WorkCalendar(settings: s)
        #expect(AlarmPlanner.decision(a, on: Day(2026, 12, 23), calendar: c) == .rings(TimeOfDay(4)))
        #expect(AlarmPlanner.decision(a, on: Day(2026, 12, 22), calendar: c) == .notScheduled)
    }

    @Test func daylightSavingAndTimeZones() {
        var a = AlarmDefinition(name: "A", time: TimeOfDay(6), schedule: .daily)
        a.skipsHolidays = true
        let start = at(Day(2027, 3, 26), 20)
        let plan = AlarmPlanner.plan([a], now: start, calendar: WorkCalendar(settings: { var s = WorkSettings(); s.holidaysEnabled = false; return s }()), timeZone: berlin)
        let fires = plan.alarms.prefix(3).map(\.nextFire)
        #expect(fires.map { TimeOfDay($0, timeZone: berlin) } == Array(repeating: TimeOfDay(6), count: 3))
        #expect(fires[1].timeIntervalSince(fires[0]) == 23 * 3600)
        let tokyo = TimeZone(identifier: "Asia/Tokyo")!
        let other = AlarmPlanner.plan([a], now: start, calendar: calendar(), timeZone: tokyo)
        #expect(TimeOfDay(other.alarms[0].nextFire, timeZone: tokyo) == TimeOfDay(6))
    }

    @Test func planIsDeterministicAndReactsToChanges() {
        var a = AlarmDefinition(name: "A", time: TimeOfDay(6), schedule: .workweek)
        a.skipsHolidays = true
        let p1 = AlarmPlanner.plan([a], now: now, calendar: calendar(), timeZone: berlin)
        let p2 = AlarmPlanner.plan([a], now: now, calendar: calendar(), timeZone: berlin)
        #expect(p1.alarms == p2.alarms)
        #expect(Set(p1.alarms.map(\.id)).count == p1.alarms.count)
        a.name = "B"
        let p3 = AlarmPlanner.plan([a], now: now, calendar: calendar(), timeZone: berlin)
        #expect(Set(p1.alarms.map(\.id)).isDisjoint(with: p3.alarms.map(\.id)))
        a.isEnabled = false
        #expect(AlarmPlanner.plan([a], now: now, calendar: calendar(), timeZone: berlin).alarms.isEmpty)
    }

    @Test func simpleSeriesUseNativeWeekly() {
        let a = AlarmDefinition(name: "A", time: TimeOfDay(6), schedule: .workweek)
        let p = AlarmPlanner.plan([a], now: now, calendar: calendar(), timeZone: berlin)
        #expect(p.alarms.count == 1)
        #expect(p.alarms[0].trigger == .weekly(TimeOfDay(6), Set(1...5)))
        #expect(p.plannedUntil[a.id] == nil)
    }

    @Test func budgetKeepsNextOccurrenceOfEveryAlarm() {
        let alarms = (0..<10).map { i in
            var a = AlarmDefinition(name: "W\(i)", time: TimeOfDay(6, i), schedule: .daily)
            a.pausesOnVacation = true
            a.wakeTask.kind = .math
            return a
        }
        let p = AlarmPlanner.plan(alarms, now: now, calendar: calendar(), timeZone: berlin, budget: 40)
        #expect(p.alarms.count == 40)
        #expect(Set(p.alarms.filter { $0.followUp == 0 }.map(\.alarmID)) == Set(alarms.map(\.id)))
        #expect(p.truncated == Set(alarms.map(\.id)))
        #expect(p.plannedUntil.values.allSatisfy { $0 < Day(2026, 12, 21).adding(60) })
    }

    @Test func followUpsAreLimitedAndEndAfterConfirmation() {
        var a = AlarmDefinition(name: "A", time: TimeOfDay(6))
        a.onceDay = Day(2026, 12, 22)
        a.wakeTask.kind = .math
        a.wakeTask.followUps = 99
        #expect(AlarmPlanner.plan([a], now: now, calendar: calendar(), timeZone: berlin).alarms.count == 1 + WakeTask.maxFollowUps)
        // Nach dem Hauptalarm bleiben die offenen Folgealarme bestehen …
        let ringing = at(Day(2026, 12, 22), 6, 1)
        #expect(AlarmPlanner.plan([a], now: ringing, calendar: calendar(), timeZone: berlin).alarms.count == WakeTask.maxFollowUps)
        // … bis das Aufwachen bestätigt ist.
        a.confirmedDays = [Day(2026, 12, 22)]
        #expect(AlarmPlanner.plan([a], now: ringing, calendar: calendar(), timeZone: berlin).alarms.isEmpty)
    }

    @Test func temporaryAlarmsDisappear() {
        var a = AlarmDefinition(name: "A", time: TimeOfDay(6))
        a.onceDay = Day(2026, 12, 22)
        #expect(AlarmPlanner.aftermath(a, now: at(Day(2026, 12, 22), 6, 5), calendar: calendar(), timeZone: berlin) == .none)
        #expect(AlarmPlanner.aftermath(a, now: at(Day(2026, 12, 22), 7), calendar: calendar(), timeZone: berlin) == .disable)
        a.isTemporary = true
        #expect(AlarmPlanner.aftermath(a, now: at(Day(2026, 12, 22), 7), calendar: calendar(), timeZone: berlin) == .remove)
        a.schedule = .daily
        #expect(AlarmPlanner.aftermath(a, now: at(Day(2026, 12, 22), 7), calendar: calendar(), timeZone: berlin) == .none)
    }

    @Test func wakeChallenges() {
        var g = SystemRandomNumberGenerator()
        for d in WakeTask.Difficulty.allCases {
            #expect((0..<20_000).allSatisfy { _ in WakeChallenge.math(d, using: &g).answer >= 0 })
        }
        #expect(WakeChallenge.matches(" ich  bin wach!", "Ich bin wach"))
        #expect(!WakeChallenge.matches("ich bin", "Ich bin wach"))
    }
}
