import Foundation

public enum AlarmDecision: Hashable, Sendable {
    case rings(TimeOfDay)
    /// Eigentlich vorgesehen, aber wegen einer Regel stumm.
    case suppressed(String)
    /// Der Wecker ist an diesem Tag gar nicht vorgesehen.
    case notScheduled
}

/// Ein konkret bei AlarmKit anzumeldender Alarm.
public struct PlannedAlarm: Hashable, Identifiable, Sendable {
    public enum Trigger: Hashable, Sendable {
        case fixed(Date)
        /// Natives Wochenschema: läuft ohne App-Start unbegrenzt und folgt der Ortszeit.
        case weekly(TimeOfDay, Set<Int>)
    }
    public let id: UUID
    public let alarmID: UUID
    public let trigger: Trigger
    public let day: Day?
    /// 0 = Hauptalarm, 1… = begrenzter Folgealarm.
    public let followUp: Int
    /// Nächster Klingelzeitpunkt.
    public let nextFire: Date
}

public struct AlarmPlan: Sendable {
    public var alarms: [PlannedAlarm]
    /// Letzter lückenlos geplanter Tag je Wecker; `nil` = unbegrenzt (natives Wochenschema).
    public var plannedUntil: [UUID: Day]
    /// Wecker, deren Vorausplanung wegen des Systemlimits gekürzt wurde.
    public var truncated: Set<UUID>

    public init(alarms: [PlannedAlarm] = [], plannedUntil: [UUID: Day] = [:], truncated: Set<UUID> = []) {
        self.alarms = alarms
        self.plannedUntil = plannedUntil
        self.truncated = truncated
    }
}

public enum AlarmPlanner {
    /// Wie weit komplexe Serien im Voraus geplant werden.
    public static let horizonDays = 60
    /// Vorsichtige eigene Obergrenze; Apple nennt das genaue Limit nicht öffentlich.
    public static let budget = 60

    // MARK: Entscheidung pro Tag

    static func baseTime(_ a: AlarmDefinition, on day: Day, calendar: WorkCalendar) -> TimeOfDay? {
        if let s = a.startDay, day < s { return nil }
        if let e = a.endDay, day > e { return nil }
        switch a.schedule {
        case .once: return a.onceDay == day ? a.time : nil
        case .daily: return a.weekdayTimes["\(day.weekday)"] ?? a.time
        case .weekdays: return a.weekdays.contains(day.weekday) ? a.weekdayTimes["\(day.weekday)"] ?? a.time : nil
        case .workweek: return day.weekday <= 5 ? a.weekdayTimes["\(day.weekday)"] ?? a.time : nil
        case .weekend: return day.weekday >= 6 ? a.weekdayTimes["\(day.weekday)"] ?? a.time : nil
        case .workdays: return calendar.isScheduledWorkday(day) ? a.time : nil
        case .interval:
            let distance = a.anchorDay.days(until: day)
            return distance >= 0 && distance % max(1, a.intervalDays) == 0 ? a.time : nil
        case .abWeeks:
            let weeks = a.anchorDay.startOfWeek.days(until: day.startOfWeek) / 7
            if weeks % 2 == 0 { return a.weekdays.contains(day.weekday) ? a.time : nil }
            return a.weekBWeekdays.contains(day.weekday) ? a.weekBTime : nil
        case .shifts:
            guard let shift = calendar.settings.shiftPlan.shift(on: day) else { return nil }
            return a.shiftTimes[shift.id.uuidString]
        case .dates: return a.dateTimes[day.description]
        }
    }

    public static func decision(_ a: AlarmDefinition, on day: Day, calendar: WorkCalendar) -> AlarmDecision {
        guard let time = baseTime(a, on: day, calendar: calendar) else { return .notScheduled }
        if a.skippedDays.contains(day) { return .suppressed("Einmalig übersprungen") }
        if a.pausesOnVacation, let v = calendar.vacation(on: day, kind: .vacation) {
            return .suppressed("Pausiert bis \(GermanText.dayMonth(v.endDay)) – \(v.title)")
        }
        if a.pausesOnTimeOff, let v = calendar.vacation(on: day, kind: .timeOff) {
            return .suppressed("Pausiert bis \(GermanText.dayMonth(v.endDay)) – \(v.title)")
        }
        if a.skipsHolidays, let h = calendar.holiday(on: day), !a.ringOnHolidays.contains(h.kind) {
            return .suppressed("Gesetzlicher Feiertag: \(h.name)")
        }
        if a.skipsHolidays, let p = calendar.personalHoliday(on: day) {
            return .suppressed("Persönlicher Feiertag: \(p.name)")
        }
        if a.onlyWorkdays || a.schedule == .workdays {
            if let f = calendar.freeDay(on: day) { return .suppressed("Freier Tag: \(f.name)") }
            if a.onlyWorkdays, !calendar.isScheduledWorkday(day) { return .suppressed("Kein Arbeitstag") }
        }
        return .rings(time)
    }

    public static func explanation(_ a: AlarmDefinition, on day: Day, calendar: WorkCalendar) -> String {
        guard a.isEnabled else { return "Wecker ist ausgeschaltet" }
        switch decision(a, on: day, calendar: calendar) {
        case .rings(let t): return "Klingelt um \(t.text)"
        case .suppressed(let reason): return "Klingelt nicht – \(reason)"
        case .notScheduled: return "Für diesen Tag nicht vorgesehen"
        }
    }

    // MARK: Nächste Termine

    public static func nextFire(_ a: AlarmDefinition, after now: Date, calendar: WorkCalendar,
                                timeZone: TimeZone = .current, searchDays: Int = 400) -> (day: Day, date: Date)? {
        guard a.isEnabled else { return nil }
        let today = Day(now, timeZone: timeZone)
        var day = today
        var limit = searchDays
        // Weit entfernte Einzeltermine direkt ansteuern.
        if a.schedule == .once {
            guard let once = a.onceDay else { return nil }
            day = once
            limit = 0
        } else if a.schedule == .dates {
            guard let last = a.dateTimes.keys.compactMap(Day.init).max() else { return nil }
            limit = max(0, today.days(until: last))
        } else if let start = a.startDay, start > today {
            day = start
        }
        for offset in 0...limit {
            let d = day.adding(offset)
            if case .rings(let time) = decision(a, on: d, calendar: calendar) {
                let date = d.date(at: time, timeZone: timeZone)
                if date > now { return (d, date) }
            }
        }
        return nil
    }

    /// Einmalige Wecker ohne Datum klingeln beim nächsten Erreichen der Uhrzeit.
    public static func resolvedOnceDay(time: TimeOfDay, now: Date, timeZone: TimeZone = .current) -> Day {
        let today = Day(now, timeZone: timeZone)
        return today.date(at: time, timeZone: timeZone) > now ? today : today.adding(1)
    }

    // MARK: Gesamtplanung

    /// Wochentage für das native Schema oder `nil`, wenn Regeln eine Einzelplanung erfordern.
    static func nativeWeekdays(_ a: AlarmDefinition, today: Day) -> Set<Int>? {
        let days: Set<Int>
        switch a.schedule {
        case .daily: days = Set(1...7)
        case .weekdays: days = a.weekdays
        case .workweek: days = Set(1...5)
        case .weekend: days = [6, 7]
        default: return nil
        }
        guard !days.isEmpty, a.weekdayTimes.isEmpty, a.startDay.map({ $0 <= today }) ?? true, a.endDay == nil,
              !a.skipsHolidays, !a.pausesOnVacation, !a.pausesOnTimeOff, !a.onlyWorkdays,
              !a.skippedDays.contains(where: { $0 >= today }), !a.wakeTask.isActive else { return nil }
        return days
    }

    public static func plan(_ alarms: [AlarmDefinition], now: Date, calendar: WorkCalendar,
                            timeZone: TimeZone = .current, horizonDays: Int = horizonDays, budget: Int = budget) -> AlarmPlan {
        let today = Day(now, timeZone: timeZone)
        var native: [PlannedAlarm] = []
        var main: [PlannedAlarm] = []
        var followUps: [PlannedAlarm] = []
        var until: [UUID: Day] = [:]

        for a in alarms where a.isEnabled {
            let signature = contentSignature(a)
            if let days = nativeWeekdays(a, today: today) {
                guard let next = nextFire(a, after: now, calendar: calendar, timeZone: timeZone) else { continue }
                let key = "\(a.id)|weekly|\(days.sorted())|\(a.time.minutes)|\(signature)"
                native.append(PlannedAlarm(id: StableID.uuid(key), alarmID: a.id, trigger: .weekly(a.time, days),
                                           day: nil, followUp: 0, nextFire: next.date))
                continue
            }
            // Der jeweils nächste Termin wird immer geplant, auch jenseits des Horizonts.
            var days = Day.range(today, today.adding(horizonDays))
            if let next = nextFire(a, after: now, calendar: calendar, timeZone: timeZone), !days.contains(next.day) {
                days.append(next.day)
            }
            until[a.id] = today.adding(horizonDays)
            for day in days {
                guard case .rings(let time) = decision(a, on: day, calendar: calendar) else { continue }
                let date = day.date(at: time, timeZone: timeZone)
                func entry(_ index: Int, _ fire: Date) -> PlannedAlarm {
                    let key = "\(a.id)|\(day)|\(Int(fire.timeIntervalSince1970))|\(index)|\(signature)"
                    return PlannedAlarm(id: StableID.uuid(key), alarmID: a.id, trigger: .fixed(fire),
                                        day: day, followUp: index, nextFire: fire)
                }
                if date > now { main.append(entry(0, date)) }
                if a.wakeTask.isActive, !a.confirmedDays.contains(day) {
                    let count = min(max(a.wakeTask.followUps, 0), WakeTask.maxFollowUps)
                    for i in 0..<count {
                        let fire = date.addingTimeInterval(Double((i + 1) * max(1, a.wakeTask.followUpMinutes)) * 60)
                        if fire > now { followUps.append(entry(i + 1, fire)) }
                    }
                }
            }
        }

        // Faire Verteilung: erst der nächste Termin jedes Weckers, dann dessen Folgealarme, dann chronologisch.
        main.sort { ($0.nextFire, $0.id.uuidString) < ($1.nextFire, $1.id.uuidString) }
        followUps.sort { ($0.nextFire, $0.followUp) < ($1.nextFire, $1.followUp) }
        var chosen = Array(native.sorted { $0.nextFire < $1.nextFire }.prefix(budget))
        var used = Set(chosen.map(\.id))
        func take(_ list: [PlannedAlarm]) {
            for item in list where chosen.count < budget && !used.contains(item.id) {
                used.insert(item.id)
                chosen.append(item)
            }
        }
        var firstDay: [UUID: Day] = [:]
        for item in main where firstDay[item.alarmID] == nil { firstDay[item.alarmID] = item.day }
        take(main.filter { firstDay[$0.alarmID] == $0.day })
        take(followUps.filter { item in item.day == today || firstDay[item.alarmID] == item.day })
        take(main)
        take(followUps)

        var truncated: Set<UUID> = []
        for (id, _) in until {
            if let missing = main.first(where: { $0.alarmID == id && !used.contains($0.id) })?.day {
                truncated.insert(id)
                until[id] = missing.adding(-1)
            }
        }
        for item in native where !used.contains(item.id) {
            truncated.insert(item.alarmID)
            until[item.alarmID] = today
        }
        return AlarmPlan(alarms: chosen.sorted { $0.nextFire < $1.nextFire }, plannedUntil: until, truncated: truncated)
    }

    /// Ändert sich etwas Sicht- oder Hörbares, erhält der Systemalarm eine neue ID und wird neu angemeldet.
    static func contentSignature(_ a: AlarmDefinition) -> String {
        "\(a.name)|\(a.sound)|\(a.colorHex)|\(a.symbol)|\(a.allowsSnooze ? a.snoozeMinutes : 0)|\(a.wakeTask.kind.rawValue)"
    }

    // MARK: Aufräumen

    public enum Aftermath: Hashable, Sendable { case none, disable, remove }

    /// Was nach dem letzten Klingeln mit einem Wecker geschieht.
    public static func aftermath(_ a: AlarmDefinition, now: Date, calendar: WorkCalendar, timeZone: TimeZone = .current) -> Aftermath {
        guard a.isEnabled, a.schedule == .once || a.schedule == .dates || a.endDay != nil else { return .none }
        // Folgealarme und Schlummern dürfen noch zu Ende laufen.
        let grace = Double(max(a.snoozeMinutes, a.wakeTask.isActive ? a.wakeTask.followUps * a.wakeTask.followUpMinutes : 0) + 5) * 60
        guard nextFire(a, after: now.addingTimeInterval(-grace), calendar: calendar, timeZone: timeZone) == nil else { return .none }
        return a.isTemporary ? .remove : .disable
    }
}

/// Reproduzierbare UUID aus Text (FNV-1a, zwei Durchläufe). Kein Sicherheitsmerkmal.
public enum StableID {
    public static func hash(_ text: String, seed: UInt64 = 0xcbf2_9ce4_8422_2325) -> UInt64 {
        var h = seed
        for b in text.utf8 { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 }
        // Abschließende Durchmischung für gut verteilte obere Bits.
        h ^= h >> 33
        h = h &* 0xff51_afd7_ed55_8ccd
        return h ^ (h >> 33)
    }

    public static func uuid(_ text: String) -> UUID {
        let a = hash(text), b = hash(text, seed: 0x9e37_79b9_7f4a_7c15)
        var bytes = (0..<8).map { UInt8(truncatingIfNeeded: a >> ($0 * 8)) } + (0..<8).map { UInt8(truncatingIfNeeded: b >> ($0 * 8)) }
        bytes[6] = (bytes[6] & 0x0f) | 0x80
        bytes[8] = (bytes[8] & 0x3f) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}
