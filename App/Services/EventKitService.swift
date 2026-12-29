import CoreLocation
import EventKit
import Foundation
import TageshainCore

/// Liest Apple-Erinnerungen und -Kalender. Schreibt oder löscht dort niemals etwas.
@MainActor
final class EventKitService {
    private let store = EKEventStore()

    static func status(_ type: EKEntityType) -> EKAuthorizationStatus { EKEventStore.authorizationStatus(for: type) }

    func requestReminders() async -> Bool { (try? await store.requestFullAccessToReminders()) ?? false }
    func requestCalendar() async -> Bool { (try? await store.requestFullAccessToEvents()) ?? false }

    struct ReminderList: Identifiable {
        let id: String
        let title: String
        let items: [Candidate]
    }

    struct Candidate: Identifiable {
        let id: String
        let reminder: Reminder
        /// Ort aus der Apple-Erinnerung, falls vorhanden.
        let place: Place?
        let isCompleted: Bool
    }

    func reminderLists(includeCompleted: Bool) async -> [ReminderList] {
        var result: [ReminderList] = []
        for calendar in store.calendars(for: .reminder) {
            let predicate = store.predicateForReminders(in: [calendar])
            let candidates: [Candidate] = await withCheckedContinuation { continuation in
                store.fetchReminders(matching: predicate) { items in
                    continuation.resume(returning: (items ?? []).filter { includeCompleted || !$0.isCompleted }.map(Self.convert))
                }
            }
            result.append(ReminderList(id: calendar.calendarIdentifier, title: calendar.title, items: candidates))
        }
        return result
    }

    nonisolated private static func convert(_ source: EKReminder) -> Candidate {
        var r = Reminder(title: source.title ?? "Erinnerung")
        r.notes = source.notes ?? ""
        r.createdAt = source.creationDate ?? .now
        r.updatedAt = .now
        // Bewusst nicht automatisch benachrichtigen: Das Original in Apple Erinnerungen erinnert weiterhin.
        r.notifies = false
        let externalID = source.calendarItemExternalIdentifier ?? source.calendarItemIdentifier
        r.externalID = "apple:" + externalID
        if let due = source.dueDateComponents, let y = due.year, let m = due.month, let d = due.day {
            r.dueDay = Day(y, m, d)
            if let h = due.hour { r.dueTime = TimeOfDay(h, due.minute ?? 0) }
        }
        switch source.priority {
        case 1...4: r.priority = .high
        case 5: r.priority = .medium
        case 6...9: r.priority = .low
        default: r.priority = .none
        }
        if source.isCompleted {
            r.isCompleted = true
            r.completedAt = source.completionDate
        }
        var problems: [String] = []
        if let rule = source.recurrenceRules?.first {
            let (converted, exact) = recurrence(rule)
            r.recurrence = converted
            if !exact || (source.recurrenceRules?.count ?? 0) > 1 { problems.append("Wiederholung vereinfacht") }
        }
        var place: Place?
        if let location = source.alarms?.compactMap(\.structuredLocation).first {
            if let geo = location.geoLocation {
                var p = Place()
                p.name = location.title ?? "Ort"
                p.symbol = "mappin"
                p.latitude = geo.coordinate.latitude
                p.longitude = geo.coordinate.longitude
                p.radius = max(100, location.radius)
                place = p
            } else { problems.append("Ort ohne Koordinaten") }
        }
        if source.url != nil { problems.append("Link nicht übernommen") }
        r.importNote = problems.isEmpty ? nil : problems.joined(separator: ", ")
        return Candidate(id: r.externalID ?? r.id.uuidString, reminder: r, place: place, isCompleted: source.isCompleted)
    }

    nonisolated static func recurrence(_ rule: EKRecurrenceRule) -> (RecurrenceRule, Bool) {
        var result = RecurrenceRule(interval: rule.interval)
        var exact = rule.setPositions == nil && rule.monthsOfTheYear == nil && rule.weeksOfTheYear == nil && rule.daysOfTheYear == nil
        // EventKit zählt Sonntag = 1.
        let days = (rule.daysOfTheWeek ?? []).map { (iso: $0.dayOfTheWeek == .sunday ? 7 : $0.dayOfTheWeek.rawValue - 1, week: $0.weekNumber) }
        switch rule.frequency {
        case .daily: result.frequency = .daily
        case .weekly:
            result.frequency = .weekly
            result.weekdays = Set(days.map(\.iso))
        case .monthly:
            if let first = days.first {
                result.frequency = .monthlyWeekday
                result.ordinalWeekday = first.iso
                result.ordinal = first.week == 0 ? 1 : first.week
                if days.count > 1 || first.week == 0 { exact = false }
            } else {
                result.frequency = .monthlyDays
                result.monthDays = Set((rule.daysOfTheMonth ?? []).map { $0.intValue < 0 ? 31 : $0.intValue })
            }
        case .yearly: result.frequency = .yearly
        @unknown default: exact = false
        }
        if let end = rule.recurrenceEnd?.endDate { result.endDay = Day(end) } else if (rule.recurrenceEnd?.occurrenceCount ?? 0) > 0 { exact = false }
        return (result, exact)
    }

    struct EventCandidate: Identifiable {
        let id: String
        let title: String
        let calendar: String
        let event: PlannerEvent
    }

    /// Einzelne Kalendertermine im Zeitraum; Serien werden als einzelne Vorkommen gelesen.
    func events(from: Day, to: Day) -> [EventCandidate] {
        let predicate = store.predicateForEvents(withStart: from.date(), end: to.adding(1).date(), calendars: nil)
        return store.events(matching: predicate).map { source in
            var e = PlannerEvent()
            e.title = source.title ?? "Termin"
            e.location = source.location ?? ""
            e.notes = source.notes ?? ""
            e.day = Day(source.startDate)
            e.isAllDay = source.isAllDay
            if source.isAllDay {
                let last = Day(source.endDate.addingTimeInterval(-1))
                if last > e.day { e.endDay = last }
            } else {
                e.start = TimeOfDay(source.startDate)
                e.durationMinutes = max(5, Int(source.endDate.timeIntervalSince(source.startDate) / 60))
            }
            let id = "calendar:\(source.calendarItemExternalIdentifier ?? source.calendarItemIdentifier)|\(e.day)|\(e.start.minutes)"
            e.externalID = id
            return EventCandidate(id: id, title: e.title, calendar: source.calendar?.title ?? "Kalender", event: e)
        }
    }
}
