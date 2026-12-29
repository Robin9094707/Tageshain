import Foundation

public enum NotificationKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case reminder, event, routine, therapy, therapySegment, timer, shopping, location, household, commitment, countdown, departure
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .reminder: "Erinnerungen"
        case .event: "Termine"
        case .routine: "Routinen"
        case .therapy: "Therapietermine"
        case .therapySegment: "Therapieabschnitte"
        case .timer: "Timer"
        case .shopping: "Einkaufslisten"
        case .location: "Orte"
        case .household: "Haushalt & Müllabfuhr"
        case .commitment: "Dranbleiben"
        case .countdown: "Vorfreude"
        case .departure: "Losgehen"
        }
    }
}

public struct NotificationPreference: Codable, Hashable, Sendable {
    public var isEnabled = true
    public var playsSound = true
    public var isTimeSensitive = false
    public init() {}
}

public struct PlannedNotification: Hashable, Identifiable, Sendable {
    public var id: String
    public var kind: NotificationKind
    public var fireDate: Date
    public var title: String
    public var body: String
    public var playsSound: Bool
    public var isTimeSensitive: Bool
    public var sourceID: UUID
    /// Die Bestätigung ist nur in der App möglich.
    public var needsApp = false
}

/// Alles, woraus Mitteilungen entstehen können.
public struct NotificationInput: Sendable {
    public var reminders: [Reminder] = []
    public var events: [PlannerEvent] = []
    public var routines: [Routine] = []
    public var therapy: [TherapySession] = []
    public var commitments: [Commitment] = []
    public var countdowns: [Countdown] = []
    public var departures: [Departure] = []
    /// Timer ohne AlarmKit-Alarm.
    public var timers: [TimerItem] = []
    public var preferences: [String: NotificationPreference] = [:]
    /// Verbirgt Therapieinhalte in Mitteilungen.
    public var discreetTherapy = true
    /// Uhrzeit für Erinnerungen, die nur ein Datum haben.
    public var allDayTime = TimeOfDay(9)
    public init() {}
}

/// Erzeugt den vollständigen Soll-Zustand aller lokalen Mitteilungen. Der Dienst in der App
/// gleicht ihn mit iOS ab, wodurch weder Dubletten noch verwaiste Mitteilungen entstehen.
public enum NotificationPlanner {
    /// iOS hält höchstens 64 ausstehende Mitteilungen. Orte nutzen bis zu 20 davon.
    public static let systemLimit = 64
    public static let horizonDays = 45

    public static func plan(_ input: NotificationInput, now: Date, calendar: WorkCalendar,
                            timeZone: TimeZone = .current, limit: Int = systemLimit) -> [PlannedNotification] {
        var result: [PlannedNotification] = []
        let today = Day(now, timeZone: timeZone)
        let range = today...today.adding(horizonDays)

        func add(_ kind: NotificationKind, _ source: UUID, _ fire: Date, _ title: String, _ body: String,
                 sound: Bool? = nil, timeSensitive: Bool? = nil, needsApp: Bool = false) {
            let pref = input.preferences[kind.rawValue] ?? NotificationPreference()
            guard pref.isEnabled, fire > now else { return }
            let playsSound = sound ?? pref.playsSound
            let urgent = timeSensitive ?? pref.isTimeSensitive
            let key = "\(kind.rawValue)|\(source)|\(Int(fire.timeIntervalSince1970))|\(title)|\(body)|\(playsSound)|\(urgent)" + (needsApp ? "|app" : "")
            result.append(PlannedNotification(id: "tg." + StableID.uuid(key).uuidString, kind: kind, fireDate: fire, title: title,
                                              body: body, playsSound: playsSound, isTimeSensitive: urgent, sourceID: source, needsApp: needsApp))
        }

        for r in input.reminders where r.isActive && r.notifies {
            let urgent = r.isTimeSensitive || (input.preferences[NotificationKind.reminder.rawValue]?.isTimeSensitive ?? false)
            if let snoozed = r.snoozedUntil, snoozed > now {
                add(.reminder, r.id, snoozed, r.title, r.details, timeSensitive: urgent)
                continue
            }
            guard let due = r.dueDay else { continue }
            // Folgetermine einer Serie werden vorausgeplant, falls die App länger nicht geöffnet wird.
            let days = r.recurrence.repeats
                ? r.recurrence.occurrences(in: range, start: r.startDay ?? due, calendar: calendar).filter { $0 > due } + [due]
                : [due]
            for day in days where range.contains(day) || day == due {
                let base = day.date(at: r.dueTime ?? input.allDayTime, timeZone: timeZone)
                for lead in Set(r.leadMinutes) {
                    let body = lead == 0 ? r.details : leadText(lead)
                    add(.reminder, r.id, base.addingTimeInterval(-Double(lead) * 60), r.title, body, timeSensitive: urgent)
                }
            }
        }

        for e in input.events {
            let kind: NotificationKind = e.style == .household ? .household : .event
            guard e.eveningBefore || !e.leadMinutes.isEmpty else { continue }
            let days = e.recurrence.repeats
                ? e.recurrence.occurrences(in: today...today.adding(horizonDays + 1), start: e.day, calendar: calendar) : [e.day]
            for day in days where !e.completedDays.contains(day) {
                if e.eveningBefore {
                    add(kind, e.id, day.adding(-1).date(at: e.eveningTime, timeZone: timeZone), e.title, "Morgen")
                }
                let base = day.date(at: e.isAllDay ? input.allDayTime : e.start, timeZone: timeZone)
                for lead in Set(e.leadMinutes) {
                    add(kind, e.id, base.addingTimeInterval(-Double(lead) * 60), e.title, lead == 0 ? e.location : leadText(lead))
                }
            }
        }

        for r in input.routines where r.notifies && r.run == nil {
            for day in Day.range(today, today.adding(14)) where r.isDue(on: day, calendar: calendar) {
                guard let time = r.time(on: day) else { continue }
                add(.routine, r.id, day.date(at: time, timeZone: timeZone), r.name, "Wenn es für dich passt, kannst du jetzt starten.")
            }
        }

        for t in input.therapy {
            if let run = t.run {
                for (i, date) in run.upcomingBoundaries(now: now) {
                    let segment = run.segments[i]
                    // Haptik übernimmt die geöffnete App, laute Alarme übernimmt AlarmKit.
                    guard segment.signal == .quiet || segment.signal == .notification else { continue }
                    let title = input.discreetTherapy ? "Zeitabschnitt beendet" : "\(segment.name) beendet"
                    let next = i + 1 < run.segments.count ? run.segments[i + 1].name : "Geplantes Ende erreicht"
                    add(.therapySegment, t.id, date, title, input.discreetTherapy ? "" : "Weiter: \(next)",
                        sound: segment.signal == .notification)
                }
            }
            guard !t.leadMinutes.isEmpty else { continue }
            let days = t.recurrence.repeats ? t.recurrence.occurrences(in: range, start: t.day, calendar: calendar) : [t.day]
            for day in days {
                let base = day.date(at: t.start, timeZone: timeZone)
                for lead in Set(t.leadMinutes) {
                    add(.therapy, t.id, base.addingTimeInterval(-Double(lead) * 60),
                        input.discreetTherapy ? "Termin" : t.title, lead == 0 ? "Jetzt" : leadText(lead))
                }
            }
        }

        for c in input.commitments {
            let urgent = c.isTimeSensitive || (input.preferences[NotificationKind.commitment.rawValue]?.isTimeSensitive ?? false)
            let strict = c.confirmation != .tap
            for day in Day.range(today, today.adding(14)) where c.state(on: day, calendar: calendar) == .open {
                let snoozed = c.snoozedUntil.flatMap { $0 > now && Day($0, timeZone: timeZone) == day ? $0 : nil }
                if let snoozed { add(.commitment, c.id, snoozed, c.title, "Hast du es inzwischen geschafft?", timeSensitive: urgent, needsApp: strict) }
                // Nachfragen nur für die nächsten Tage, damit andere Mitteilungen Platz behalten.
                for (i, minute) in c.askMinutes.enumerated() where i == 0 || today.days(until: day) <= 2 {
                    let fire = day.date(at: TimeOfDay(minutes: minute), timeZone: timeZone)
                    if let snoozed, fire <= snoozed { continue }
                    add(.commitment, c.id, fire, c.title, i == 0 ? "Zeit dafür. Bestätige, wenn du es gemacht hast." : "Hast du es schon geschafft?", timeSensitive: urgent, needsApp: strict)
                }
            }
        }

        for c in input.countdowns where c.notifies {
            guard let day = c.next(from: today) else { continue }
            add(.countdown, c.id, day.adding(-1).date(at: input.allDayTime, timeZone: timeZone), c.title, "Morgen ist es so weit.")
            add(.countdown, c.id, day.date(at: min(input.allDayTime, c.time ?? input.allDayTime), timeZone: timeZone), c.title, "Heute ist es so weit.")
        }

        for d in input.departures where d.notifies {
            // Alle Schritte nur für die nächsten Tage, damit andere Mitteilungen Platz behalten.
            for day in Day.range(today, d.recurrence.repeats ? today.adding(3) : today.adding(horizonDays)) where d.recurrence.repeats ? d.recurrence.occurs(on: day, start: d.day, calendar: calendar) : d.day == day {
                let leave = TimeOfDay(d.leaveDate(on: day, timeZone: timeZone), timeZone: timeZone).text
                for m in d.moments(on: day, timeZone: timeZone) {
                    switch m.role {
                    case .step(let id): if !d.isChecked(id, on: day) { add(.departure, d.id, m.start, m.title, "Losgehen um \(leave) Uhr, \(d.title)") }
                    case .leave: add(.departure, d.id, m.start, "Jetzt losgehen", "\(d.title) um \(d.arrival.text) Uhr")
                    case .arrive: break
                    }
                }
            }
        }

        for t in input.timers where t.phase == .running {
            if let end = t.endDate { add(.timer, t.id, end, t.name, "Der Timer ist abgelaufen.") }
        }

        var seen: Set<String> = []
        return Array(result.filter { seen.insert($0.id).inserted }
            .sorted { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }.prefix(max(0, limit)))
    }

    static func leadText(_ minutes: Int) -> String {
        switch minutes {
        case 0: "Jetzt"
        case 1440: "Morgen"
        case let m where m % 1440 == 0: "In \(m / 1440) Tagen"
        default: "In \(GermanText.duration(minutes: minutes))"
        }
    }
}
