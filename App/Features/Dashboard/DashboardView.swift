import SwiftUI
import TageshainCore

struct DashboardView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isCustomizing = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: theme.spacing) {
                    DashboardHeader().arrival(.today)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: theme.spacing, alignment: .top)], spacing: theme.spacing) {
                        let rows = DashboardLayout.rows(visible, compact: typeSize.isAccessibilitySize ? [] : model.settings.compactCards)
                        ForEach(rows, id: \.first) { row in
                            HStack(spacing: theme.spacing) { ForEach(row) { slot($0, isAlone: row.count == 1) } }.fixedSize(horizontal: false, vertical: true).gentleScroll().arrival(.today, order: 1 + min(rows.firstIndex(of: row) ?? 0, 5))
                        }
                    }
                    .animation(theme.animation, value: visible).animation(theme.animation, value: model.settings.compactCards)
                }
                .padding(.horizontal).padding(.bottom, 24)
            }
            .contentMargins(.bottom, 70, for: .scrollContent)
            .themedBackground()
            .overlay(alignment: .bottomTrailing) { PlusButton() }
            .navigationTitle("Heute")
            .toolbar {
                ToolbarItem { Button("Startseite anpassen", systemImage: "slider.horizontal.3") { isCustomizing = true } }
            }
            .sheet(isPresented: $isCustomizing) { NavigationStack { DashboardSettings().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig", systemImage: "checkmark") { isCustomizing = false } } } }.presentationDetents([.medium, .large]).presentationBackgroundInteraction(.enabled(upThrough: .medium)) }
        }
    }

    /// Karten, die gerade wirklich etwas zeigen.
    private var visible: [DashboardCard] {
        model.settings.dashboard.filter { card in
            switch card {
            case .timers: model.timers.contains { $0.phase == .running || $0.phase == .paused }
            case .therapy: model.settings.therapyEnabled
            case .vacation: model.vacations.contains { $0.endDay >= model.today }
            case .departure: model.nextDeparture != nil
            case .evening: model.offersEvening
            case .lastTime: !model.lastTimes.isEmpty
            case .reminders: !model.showsDayTimeline || !model.untimedDueReminders.isEmpty
            default: true
            }
        }
    }

    private func slot(_ card: DashboardCard, isAlone: Bool) -> some View {
        let isCompact = model.isCompact(card) && card != .quickActions && !typeSize.isAccessibilitySize
        return Group { if isCompact { DashboardTile(card: card, isAlone: isAlone) } else { view(for: card) } }
            .environment(\.cardTint, model.settings.cardColors[card.rawValue].map { Color(hex: $0) })
            .contentShape(.contextMenuPreview, .rect(cornerRadius: 24, style: .continuous))
            .contextMenu {
                if card != .quickActions {
                    Button(isCompact ? "Ganze Breite" : "Halbe Breite", systemImage: isCompact ? "rectangle.fill" : "rectangle.split.2x1.fill") { model.setCompact(card, !model.isCompact(card)) }
                }
                CardColorMenu(card: card)
                if card != visible.first { Button("Nach oben", systemImage: "arrow.up") { move(card, -1) } }
                if card != visible.last { Button("Nach unten", systemImage: "arrow.down") { move(card, 1) } }
                Button("Startseite anpassen", systemImage: "slider.horizontal.3") { isCustomizing = true }
                Button("Ausblenden", systemImage: "eye.slash", role: .destructive) { model.hide(card) }
            }
    }

    private func move(_ card: DashboardCard, _ step: Int) {
        let shown = visible
        model.updateSettings { $0.dashboard = DashboardLayout.moved(card, by: step, in: $0.dashboard, visible: shown) }
        Haptics.play(.selection)
    }

    @ViewBuilder
    private func view(for card: DashboardCard) -> some View {
        switch card {
        case .progress: ProgressCard()
        case .quickActions: QuickActionsCard()
        case .nextAlarm: NextAlarmCard()
        case .nextEvent: EventsCard()
        case .reminders: RemindersCard()
        case .timers: if model.timers.contains(where: { $0.phase == .running || $0.phase == .paused }) { TimersCard() }
        case .routines: RoutinesCard()
        case .shopping: ShoppingCard()
        case .vacation: VacationCard()
        case .therapy: if model.settings.therapyEnabled { TherapyCard() }
        case .countdown: CountdownCard()
        case .grove: GroveCard()
        case .commitments: CommitmentCard()
        case .departure: DepartureCard()
        case .evening: EveningCard()
        case .lastTime: LastTimeCard()
        case .timeline: TimelineCard(visible: visible)
        }
    }
}

private struct ProgressCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        let open = model.dueTodayReminders.count
        let done = model.completedTodayCount
        let total = open + done
        HStack(spacing: 18) {
            ProgressRing(value: total == 0 ? 0 : Double(done) / Double(total), color: theme.accent, width: 10).frame(width: 74, height: 74)
                .overlay { Image(systemName: total > 0 && open == 0 ? "checkmark" : "leaf.fill").font(.title3).foregroundStyle(theme.accent).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: 4) {
                Text("Mein Tag").font(.headline)
                Text(verbatim: total == 0 ? "Heute ist nichts fällig. Genieß den Freiraum." : open == 0 ? "Alles für heute erledigt." : "\(done) von \(total) Aufgaben erledigt")
                    .font(.subheadline).foregroundStyle(.secondary)
                let count = model.events(on: model.today).count
                if count > 0 { Text(verbatim: count == 1 ? "1 Termin heute" : "\(count) Termine heute").font(.subheadline).foregroundStyle(.secondary) }
            }
        }
        .card()
    }
}

private struct QuickActionsCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.cardTint) private var tint

    var body: some View {
        ScrollView(.horizontal) {
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    ForEach(model.settings.quickActions.filter(model.isAvailable)) { action in
                        Button { Haptics.play(.tap); model.perform(action) } label: {
                            VStack(spacing: 6) {
                                Image(systemName: action.symbol).font(.title3).foregroundStyle(tint ?? theme.accent).frame(height: 24)
                                Text(verbatim: action.title).font(.caption.weight(.medium))
                            }
                            .frame(minWidth: 68).padding(.vertical, 12).padding(.horizontal, 8)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.soft)
                        .glassEffect(theme.glass.interactive(), in: .rect(cornerRadius: 20))
                        .accessibilityLabel(action.adds ? "\(action.title) hinzufügen" : action.title)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .scrollIndicators(.hidden).scrollClipDisabled()
    }
}

private struct NextAlarmCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { model.router.tab = .alarms; model.router.alarmSection = 0 } label: {
            VStack(alignment: .leading, spacing: 8) {
                CardHeader(title: "Nächster Wecker", symbol: "alarm.fill")
                if let next = model.nextAlarm() {
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: TimeOfDay(next.date).text).font(.system(.largeTitle, design: .rounded, weight: .semibold)).monospacedDigit()
                        Text(verbatim: GermanText.relative(Day(next.date), today: model.today)).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 4) {
                        Text(verbatim: next.alarm.name + " ·")
                        Text("in \(Text(next.date, style: .relative))")
                    }.font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    if model.alarmService.authorization != .authorized {
                        Label("Wecker sind noch nicht erlaubt", systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.orange)
                    }
                } else { Text("Kein Wecker aktiv").foregroundStyle(.secondary) }
            }
            .card()
        }
        .buttonStyle(.soft)
    }
}

private struct EventsCard: View {
    @Environment(AppModel.self) private var model

    private var upcoming: [(day: Day, event: PlannerEvent)] {
        let now = TimeOfDay(.now).minutes
        var result = model.events(on: model.today).filter { $0.isAllDay || $0.endMinutes > now }.map { (model.today, $0) }
        for offset in 1...7 where result.isEmpty { result = model.events(on: model.today.adding(offset)).map { (model.today.adding(offset), $0) } }
        return Array(result.prefix(4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Termine", symbol: "calendar")
            let items = upcoming
            if items.isEmpty { Text("In den nächsten Tagen ist nichts geplant.").font(.subheadline).foregroundStyle(.secondary) }
            if let day = items.first?.day, day != model.today { Text(verbatim: GermanText.relative(day, today: model.today)).font(.footnote.weight(.semibold)).foregroundStyle(.secondary) }
            ForEach(items, id: \.event.id) { item in
                Button { model.router.sheet = .event(item.event) } label: {
                    HStack(spacing: 12) {
                        Capsule().fill(model.color(for: item.event)).frame(width: 4)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: item.event.title).font(.body.weight(.medium)).lineLimit(1)
                            Text(verbatim: item.event.timeText).font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                        }
                        Spacer(minLength: 0)
                    }.fixedSize(horizontal: false, vertical: true).contentShape(.rect)
                }.buttonStyle(.soft)
            }
        }
        .card()
    }
}

private struct RemindersCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        // Aufgaben mit Uhrzeit stehen schon in der Zeitleiste darüber.
        let due = ReminderGrouping.sorted(model.showsDayTimeline ? model.untimedDueReminders : model.dueTodayReminders, by: .due)
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Offene Aufgaben", symbol: "checklist")
            if due.isEmpty { Text("Für heute ist nichts offen.").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(due.prefix(5)) { ReminderRow(reminder: $0) }
            if due.count > 5 { Button("Alle \(due.count) anzeigen") { model.router.tab = .lists; model.router.listSection = 0 }.font(.subheadline) }
        }
        .animation(theme.animation, value: due.map(\.id))
        .card()
    }
}

private struct TimersCard: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Aktive Timer", symbol: "timer")
            ForEach(model.timers.filter { $0.phase == .running || $0.phase == .paused }) { t in
                HStack {
                    SymbolBadge(symbol: t.symbol, color: Color(hex: t.colorHex))
                    Text(verbatim: t.name)
                    Spacer()
                    TimerCountdown(timer: t).font(.title3.weight(.semibold))
                    Button(t.phase == .running ? "Pause" : "Fortsetzen", systemImage: t.phase == .running ? "pause.fill" : "play.fill") {
                        t.phase == .running ? model.pauseTimer(t) : model.resumeTimer(t)
                    }.labelStyle(.iconOnly).buttonStyle(.glass)
                }
            }
        }
        .card()
    }
}

private struct RoutinesCard: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let today = model.today
        let calendar = model.workCalendar
        let due = model.routines.filter { $0.run != nil || $0.isDue(on: today, calendar: calendar) }
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Routinen", symbol: "sparkles")
            if due.isEmpty { Text("Heute steht keine Routine an.").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(due.prefix(4)) { r in
                let isDone = r.run == nil && model.routineLogs.contains { $0.routineID == r.id && $0.day == today }
                Button { model.startRoutine(r.id); model.router.sheet = .runRoutine(r.id) } label: {
                    HStack(spacing: 12) {
                        SymbolBadge(symbol: r.symbol, color: Color(hex: r.colorHex))
                        VStack(alignment: .leading) {
                            Text(verbatim: r.name).font(.body.weight(.medium))
                            Text(verbatim: r.run != nil ? "Läuft: \(r.currentStep?.title ?? "")" : isDone ? "Heute erledigt" : r.time(on: today).map { "\($0.text) Uhr" } ?? "Flexibel")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: isDone ? "checkmark.circle.fill" : "play.circle.fill").font(.title2).foregroundStyle(Color(hex: r.colorHex)).accessibilityHidden(true)
                    }.contentShape(.rect)
                }
                .buttonStyle(.soft).disabled(r.steps.isEmpty)
            }
        }
        .card()
    }
}

private struct ShoppingCard: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let lists = model.shoppingLists.filter { !$0.isArchived }
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Einkaufslisten", symbol: "cart.fill")
            if lists.isEmpty { Text("Noch keine Einkaufsliste angelegt.").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(lists.prefix(3)) { list in
                Button { model.router.tab = .lists; model.router.listSection = 1 } label: {
                    HStack(spacing: 12) {
                        ProgressRing(value: list.progress, color: Color(hex: list.colorHex), width: 5).frame(width: 34, height: 34)
                        Text(verbatim: list.name).font(.body.weight(.medium))
                        Spacer()
                        Text(verbatim: "\(list.items.count - list.openItems.count)/\(list.items.count)").foregroundStyle(.secondary).monospacedDigit()
                    }.contentShape(.rect)
                }.buttonStyle(.soft)
            }
        }
        .card()
    }
}

private struct VacationCard: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let today = model.today
        let next = model.vacations.filter { $0.endDay >= today }.min { $0.startDay < $1.startDay }
        if let next {
            VStack(alignment: .leading, spacing: 8) {
                CardHeader(title: next.type.title, symbol: "beach.umbrella.fill")
                Text(verbatim: next.title).font(.headline)
                Text(verbatim: VacationText.countdown(next, today: today)).font(.subheadline).foregroundStyle(.secondary)
            }
            .card()
        }
    }
}

private struct TherapyCard: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardHeader(title: "Nächste Therapie", symbol: "person.2.fill")
            if model.settings.locksTherapy && !model.lock.isTherapyUnlocked {
                Label("Geschützt", systemImage: "lock.fill").foregroundStyle(.secondary)
            } else if let next = model.nextTherapy() {
                Text(verbatim: GermanText.relative(next.day, today: model.today)).font(.headline)
                Text(verbatim: "\(next.session.timeText) · \(next.session.title)").font(.subheadline).foregroundStyle(.secondary)
            } else { Text("Kein Termin geplant").font(.subheadline).foregroundStyle(.secondary) }
        }
        .card()
    }
}
