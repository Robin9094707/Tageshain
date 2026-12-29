import Foundation
import Testing
@testable import TageshainCore

let berlin = TimeZone(identifier: "Europe/Berlin")!
func at(_ d: Day, _ h: Int, _ m: Int = 0, _ tz: TimeZone = berlin) -> Date { d.date(at: TimeOfDay(h, m), timeZone: tz) }

@Suite struct TimeTests {
    @Test func dayNumbersRoundTrip() {
        #expect(Day(1970, 1, 1).number == 0)
        for n in stride(from: -200_000, through: 200_000, by: 37) { #expect(Day(number: n).number == n) }
        #expect(Day(2026, 12, 29).weekday == 2)
        #expect(Day(2024, 2, 28).adding(1) == Day(2024, 2, 29))
        #expect(Day(2026, 1, 31).addingMonths(1) == Day(2026, 2, 28))
        #expect(Day(2026, 1, 15).addingMonths(-1) == Day(2025, 12, 15))
        #expect(Day(2026, 12, 31).isoWeek == 53)
        #expect(Day(2027, 1, 4).isoWeek == 1)
    }

    @Test func parsingRejectsInvalidDays() {
        #expect(Day("2026-02-30") == nil)
        #expect(Day("quatsch") == nil)
        #expect(Day("2028-02-29") == Day(2028, 2, 29))
    }

    @Test func daylightSavingKeepsWallClock() {
        // 29.03.2026: Uhren springen von 02:00 auf 03:00.
        let before = at(Day(2026, 3, 28), 7), after = at(Day(2026, 3, 29), 7)
        #expect(after.timeIntervalSince(before) == 23 * 3600)
        #expect(at(Day(2026, 10, 25), 7).timeIntervalSince(at(Day(2026, 10, 24), 7)) == 25 * 3600)
        // Nicht existierende Uhrzeit bleibt am selben Tag.
        #expect(Day(at(Day(2026, 3, 29), 2, 30), timeZone: berlin) == Day(2026, 3, 29))
    }

    @Test func recurrenceRules() {
        let start = Day(2026, 1, 5) // Montag
        #expect(RecurrenceRule(.daily, interval: 3).occurs(on: Day(2026, 1, 11), start: start))
        #expect(!RecurrenceRule(.daily, interval: 3).occurs(on: Day(2026, 1, 12), start: start))
        let biweekly = RecurrenceRule(.weekly, interval: 2, weekdays: [1, 4])
        #expect(biweekly.occurrences(in: start...Day(2026, 1, 31), start: start) == [5, 8, 19, 22].map { Day(2026, 1, $0) })
        #expect(RecurrenceRule(.monthlyDays, monthDays: [31]).occurs(on: Day(2026, 2, 28), start: start))
        #expect(!RecurrenceRule(.monthlyDays, monthDays: [31]).occurs(on: Day(2026, 1, 30), start: start))
        let lastFriday = RecurrenceRule(.monthlyWeekday, ordinal: -1, ordinalWeekday: 5)
        #expect(lastFriday.next(from: Day(2026, 2, 1), start: start) == Day(2026, 2, 27))
        let firstMonday = RecurrenceRule(.monthlyWeekday, ordinal: 1, ordinalWeekday: 1)
        #expect(firstMonday.next(from: Day(2026, 1, 6), start: start) == Day(2026, 2, 2))
        #expect(RecurrenceRule(.yearly).next(from: Day(2025, 1, 1), start: Day(2024, 2, 29)) == Day(2025, 2, 28))
        #expect(RecurrenceRule(.weekdaysOnly).next(from: Day(2026, 1, 10), start: start) == Day(2026, 1, 12))
    }

    @Test func recurrenceEndAndExceptions() {
        let start = Day(2026, 1, 5)
        let rule = RecurrenceRule(.daily, endDay: Day(2026, 1, 8), exceptions: [Day(2026, 1, 6)])
        #expect(rule.occurrences(in: start...Day(2026, 1, 20), start: start) == [5, 7, 8].map { Day(2026, 1, $0) })
        #expect(rule.next(from: Day(2026, 1, 9), start: start) == nil)
        #expect(RecurrenceRule().next(from: Day(2026, 1, 6), start: start) == nil)
    }
}

@Suite struct HolidayTests {
    @Test func easter() {
        #expect(HolidayCalculator.easterSunday(2024) == Day(2024, 3, 31))
        #expect(HolidayCalculator.easterSunday(2025) == Day(2025, 4, 20))
        #expect(HolidayCalculator.easterSunday(2026) == Day(2026, 4, 5))
        #expect(HolidayCalculator.easterSunday(2027) == Day(2027, 3, 28))
        #expect(HolidayCalculator.easterSunday(2038) == Day(2038, 4, 25))
        #expect(HolidayCalculator.repentanceDay(2026) == Day(2026, 11, 18))
        #expect(HolidayCalculator.repentanceDay(2023) == Day(2023, 11, 22))
    }

    /// Anzahl gesetzlicher Feiertage 2026 je Land (ohne kommunale Sonderfälle).
    @Test(arguments: [(FederalState.bw, 12), (.by, 12), (.be, 10), (.bb, 12), (.hb, 10), (.hh, 10), (.he, 10), (.mv, 11),
                      (.ni, 10), (.nw, 11), (.rp, 11), (.sl, 12), (.sn, 11), (.st, 11), (.sh, 10), (.th, 11)])
    func countPerState(state: FederalState, count: Int) {
        #expect(HolidayCalculator.holidays(year: 2026, state: state).count == count)
    }

    @Test func regionalAndHistoricRules() {
        func kinds(_ y: Int, _ s: FederalState, _ r: RegionalHolidayOptions = .init()) -> Set<HolidayKind> {
            Set(HolidayCalculator.holidays(year: y, state: s, regional: r).map(\.kind))
        }
        #expect(!kinds(2018, .be).contains(.frauentag))
        #expect(kinds(2019, .be).contains(.frauentag))
        #expect(!kinds(2022, .mv).contains(.frauentag))
        #expect(kinds(2023, .mv).contains(.frauentag))
        #expect(kinds(2017, .nw).contains(.reformationstag))
        #expect(!kinds(2016, .ni).contains(.reformationstag))
        #expect(kinds(2025, .be).contains(.tagDerBefreiung))
        #expect(!kinds(2026, .be).contains(.tagDerBefreiung))
        var r = RegionalHolidayOptions()
        r.mariaeHimmelfahrtBayern = true
        r.friedensfestAugsburg = true
        r.fronleichnamRegional = true
        #expect(kinds(2026, .by, r).isSuperset(of: [.mariaeHimmelfahrt, .friedensfest]))
        #expect(kinds(2026, .sn, r).contains(.fronleichnam))
        #expect(!kinds(2026, .be, r).contains(.fronleichnam))
    }

    @Test func workCalendar() {
        var s = WorkSettings()
        s.state = .by
        s.freeDays = [NamedDay(name: "Brückentag", day: Day(2026, 1, 5))]
        s.extraWorkdays = [NamedDay(name: "Sonderschicht", day: Day(2026, 1, 10))]
        let c = WorkCalendar(settings: s, vacations: [Vacation(title: "Ski", start: Day(2026, 1, 12), end: Day(2026, 1, 16))])
        #expect(c.nonWorkReason(Day(2026, 1, 5)) == "Brückentag")
        #expect(c.nonWorkReason(Day(2026, 1, 6)) == "Heilige Drei Könige")
        #expect(c.isWorkday(Day(2026, 1, 7)))
        #expect(c.isWorkday(Day(2026, 1, 10)))
        #expect(c.nonWorkReason(Day(2026, 1, 14)) == "Ski")
        #expect(RecurrenceRule(.workdays).next(from: Day(2026, 1, 12), start: Day(2026, 1, 1), calendar: c) == Day(2026, 1, 19))
    }

    @Test func shiftPlanCycleAndOverride() {
        let early = Shift(name: "Früh"), late = Shift(name: "Spät")
        var plan = ShiftPlan()
        plan.isEnabled = true
        plan.shifts = [early, late]
        plan.anchorDay = Day(2026, 1, 5)
        plan.cycle = [early.id.uuidString, late.id.uuidString, ""]
        plan.overrides["2026-01-05"] = ""
        #expect(plan.shift(on: Day(2026, 1, 5)) == nil)
        #expect(plan.shift(on: Day(2026, 1, 6))?.name == "Spät")
        #expect(plan.shift(on: Day(2026, 1, 8))?.name == "Früh")
        #expect(plan.shift(on: Day(2026, 1, 4)) == nil)
        #expect(plan.shift(on: Day(2026, 1, 3))?.name == "Spät")
    }

    @Test func vacationPhases() {
        let v = Vacation(title: "Ski", start: Day(2026, 1, 12), end: Day(2026, 1, 16))
        #expect(v.phase(today: Day(2026, 1, 10)) == .upcoming(days: 2))
        #expect(v.phase(today: Day(2026, 1, 13)) == .running(day: 2, of: 5))
        #expect(v.phase(today: Day(2026, 1, 17)) == .past)
    }
}
