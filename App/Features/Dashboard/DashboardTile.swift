import SwiftUI
import TageshainCore

/// Halbe Karte der Startseite: ein Wert auf einen Blick, Antippen führt in den Bereich.
struct DashboardTile: View {
    let card: DashboardCard
    /// Steht allein in der Zeile und darf die ganze Breite nutzen.
    var isAlone = false
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.cardTint) private var tint

    private struct Face {
        var value: String
        var detail: String
        var progress: Double?
        var action: () -> Void
    }

    var body: some View {
        let face = face
        let accent = tint ?? theme.accent
        Button { Haptics.play(.tap); face.action() } label: {
            let icon = Image(systemName: card.symbol).font(.body.weight(.semibold)).foregroundStyle(accent)
                .frame(width: 34, height: 34).background(accent.opacity(0.15), in: .circle).accessibilityHidden(true)
            let value = Text(verbatim: face.value).font(.system(.title2, design: .rounded, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText())
            let labels = VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: card.title).font(.subheadline.weight(.semibold))
                Text(verbatim: face.detail).font(.footnote).foregroundStyle(.secondary)
            }.lineLimit(1).minimumScaleFactor(0.8)
            Group {
                if isAlone {
                    HStack(spacing: 14) { icon; labels; Spacer(minLength: 0); value }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top) {
                            icon
                            Spacer(minLength: 0)
                            if let p = face.progress { ProgressRing(value: p, color: accent, width: 5).frame(width: 30, height: 30).accessibilityHidden(true) }
                        }
                        Spacer(minLength: 2)
                        value
                        labels
                    }.frame(maxWidth: .infinity, minHeight: 112, maxHeight: .infinity, alignment: .leading)
                }
            }
            .card()
        }
        .buttonStyle(.soft).accessibilityElement(children: .combine)
    }

    private func ratio(_ done: Int, _ total: Int) -> Double { total == 0 ? 0 : Double(done) / Double(total) }

    private var face: Face {
        let router = model.router, today = model.today
        func list(_ section: Int) { router.tab = .lists; router.listSection = section }
        switch card {
        case .progress:
            let open = model.dueTodayReminders.count, done = model.completedTodayCount
            return Face(value: open + done == 0 ? "Frei" : "\(done)/\(open + done)", detail: open == 0 ? "Nichts mehr offen" : "\(open) noch offen", progress: ratio(done, open + done)) { list(0) }
        case .quickActions:
            return Face(value: "Neu", detail: "Aufgabe anlegen") { model.perform(.reminder) }
        case .nextAlarm:
            let next = model.nextAlarm()
            return Face(value: next.map { TimeOfDay($0.date).text } ?? "Aus", detail: next.map { "\(GermanText.relative(Day($0.date), today: today)) · \($0.alarm.name)" } ?? "Kein Wecker aktiv") { router.tab = .alarms; router.alarmSection = 0 }
        case .nextEvent:
            let now = TimeOfDay(.now).minutes
            var next = model.events(on: today).first { !$0.isAllDay && $0.endMinutes > now }.map { (today, $0) }
            for offset in 1...7 where next == nil { next = model.events(on: today.adding(offset)).first.map { (today.adding(offset), $0) } }
            return Face(value: next.map { $0.1.isAllDay ? "Ganztägig" : $0.1.start.text } ?? "Frei", detail: next.map { "\($0.0 == today ? "" : GermanText.relative($0.0, today: today) + " · ")\($0.1.title)" } ?? "Nichts geplant") { router.openTimeline(on: next?.0 ?? today, minute: next.map { $0.1.isAllDay ? 7 * 60 : $0.1.start.minutes } ?? now) }
        case .timeline:
            let now = TimeOfDay(.now).minutes
            let next = model.timeline(on: today).first { ($0.start ?? -1) >= now && !$0.isDone }
            return Face(value: next.map { TimeOfDay(minutes: $0.start ?? 0).text } ?? "Frei", detail: next?.title ?? "Heute nichts mehr") { router.openTimeline(on: today, minute: next?.start ?? now) }
        case .reminders:
            let due = ReminderGrouping.sorted(model.dueTodayReminders, by: .due)
            return Face(value: "\(due.count)", detail: due.first?.title ?? "Nichts offen") { list(0) }
        case .timers:
            let active = model.timers.filter { $0.phase == .running || $0.phase == .paused }
            return Face(value: "\(active.count)", detail: active.first?.name ?? "Kein Timer aktiv") { router.tab = .alarms; router.alarmSection = 1 }
        case .routines:
            let due = model.routines.filter { $0.run != nil || $0.isDue(on: today, calendar: model.workCalendar) }
            let done = due.filter { r in r.run == nil && model.routineLogs.contains { $0.routineID == r.id && $0.day == today } }.count
            return Face(value: due.isEmpty ? "Frei" : "\(done)/\(due.count)", detail: due.first?.name ?? "Heute keine", progress: due.isEmpty ? nil : ratio(done, due.count)) { list(2) }
        case .shopping:
            let lists = model.shoppingLists.filter { !$0.isArchived }
            let shown = lists.first { !$0.openItems.isEmpty } ?? lists.first
            return Face(value: "\(shown?.openItems.count ?? 0)", detail: shown?.name ?? "Noch keine Liste", progress: shown.map(\.progress)) { list(1) }
        case .vacation:
            let next = model.vacations.filter { $0.endDay >= today }.min { $0.startDay < $1.startDay }
            let days = next.map { today.days(until: $0.startDay) } ?? 0
            return Face(value: next == nil ? "–" : days > 0 ? "\(days)" : "Jetzt", detail: next.map { days > 0 ? "Tage bis \($0.title)" : $0.title } ?? "Nichts geplant") { router.tab = .more }
        case .therapy:
            if model.settings.locksTherapy && !model.lock.isTherapyUnlocked { return Face(value: "•••", detail: "Geschützt") { model.openMore(.therapy) } }
            let next = model.nextTherapy()
            return Face(value: next.map { GermanText.relative($0.day, today: today) } ?? "–", detail: next?.session.timeText ?? "Kein Termin geplant") { model.openMore(.therapy) }
        case .countdown:
            let next = model.upcomingCountdowns.first
            let face = next?.item.display(now: .now)
            return Face(value: face.map { $0.value == "0" ? "Heute" : "\($0.value) \($0.label)" } ?? "–", detail: next?.item.title ?? "Worauf freust du dich?", progress: next.map { $0.item.progress(on: today) }) { model.openMore(.countdowns) }
        case .grove:
            let week = model.grove(containing: today)
            return Face(value: "\(week.total)", detail: "Diese Woche erledigt") { router.sheet = .grove }
        case .departure:
            let next = model.nextDeparture
            return Face(value: next.map { TimeOfDay($0.item.leaveDate(on: $0.day)).text } ?? "–", detail: next?.item.title ?? "Nichts geplant") { if let next { router.sheet = .runDeparture(next.item.id) } else { model.openMore(.departures) } }
        case .evening:
            let open = model.dueTodayReminders.count
            return Face(value: open == 0 ? "Ruhe" : "\(open) offen", detail: "Abendblick") { router.sheet = .evening }
        case .lastTime:
            let first = model.sortedLastTimes.first
            return Face(value: first?.ago(on: today) ?? "–", detail: first?.title ?? "Zuletzt gemacht", progress: first?.progress(on: today).map { min($0, 1) }) { model.openMore(.lastTimes) }
        case .commitments:
            let due = model.commitmentsDue(on: today)
            let done = due.filter { $0.state(on: today, calendar: model.workCalendar) == .done }.count
            return Face(value: due.isEmpty ? "Frei" : "\(done)/\(due.count)", detail: due.first { $0.state(on: today, calendar: model.workCalendar) != .done }?.title ?? (due.isEmpty ? "Heute steht nichts an" : "Alles geschafft"), progress: due.isEmpty ? nil : ratio(done, due.count)) { model.openMore(.commitments) }
        }
    }
}
