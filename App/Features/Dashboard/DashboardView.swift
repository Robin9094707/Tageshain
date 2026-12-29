import SwiftUI
import TageshainCore

struct DashboardView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var isCustomizing = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: theme.spacing) {
                    header
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: theme.spacing, alignment: .top)], spacing: theme.spacing) {
                        ForEach(model.settings.dashboard) { card in view(for: card) }
                    }
                }
                .padding(.horizontal).padding(.bottom, 24)
            }
            .themedBackground()
            .navigationTitle("Heute")
            .toolbar {
                if model.settings.assistantEnabled {
                    ToolbarItem { Button("Hain-Assistent", systemImage: "wand.and.stars") { model.router.sheet = .assistant } }
                }
                ToolbarSpacer(.fixed)
                ToolbarItem { Button("Startseite anpassen", systemImage: "slider.horizontal.3") { isCustomizing = true } }
            }
            .sheet(isPresented: $isCustomizing) { NavigationStack { DashboardSettings().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig", systemImage: "checkmark") { isCustomizing = false } } } } }
        }
    }

    private var greeting: String {
        let name = model.settings.nickname.isEmpty ? "" : ", \(model.settings.nickname)"
        let day = model.today
        if model.settings.easterEggs, day.month == 1, day.day == 1 { return "Frohes neues Jahr\(name)" }
        if let b = model.settings.birthday, b.month == day.month, b.day == day.day { return "Alles Gute zum Geburtstag\(name)" }
        switch TimeOfDay(.now).hour {
        case 5..<11: return "Guten Morgen\(name)"
        case 11..<17: return "Guten Tag\(name)"
        case 17..<23: return "Guten Abend\(name)"
        default: return "Gute Nacht\(name)"
        }
    }

    /// Landschaft passend zur Uhrzeit mit Begrüßung und Datum.
    private var header: some View {
        let now = TimeOfDay(.now)
        let hour = Double(now.minutes) / 60
        return Button { Haptics.play(.tap); model.router.plannerDay = model.today; model.router.tab = .planner } label: { VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: greeting).font(.title.bold())
            Text(verbatim: GermanText.long(model.today)).font(.subheadline.weight(.medium)).opacity(0.85)
            if let holiday = model.workCalendar.holiday(on: model.today) { Label(holiday.name, systemImage: "star.fill").font(.subheadline.weight(.medium)).opacity(0.85) }
            Spacer(minLength: 92)
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(Sky.text(hour))
        .padding(20).frame(maxWidth: .infinity, minHeight: 190, alignment: .topLeading)
        .background { Landscape(hour: hour, accent: theme.accent) }
        .clipShape(.rect(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.10), radius: 14, y: 6)
        .accessibilityElement(children: .combine)
        }.buttonStyle(.plain).accessibilityHint("Öffnet die Zeitleiste")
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

    private struct Action: Identifiable {
        let id: String
        let symbol: String
        let sheet: Router.Sheet
        var adds = true
    }

    private var actions: [Action] {
        let today = model.today
        var alarm = AlarmDefinition(name: "Wecker", time: TimeOfDay(7))
        alarm.isTemporary = true
        var routine = Routine()
        routine.startDay = today
        var list = [Action(id: "Erinnerung", symbol: "checklist", sheet: .reminder(Reminder(title: "", dueDay: today))),
                    Action(id: "Wecker", symbol: "alarm", sheet: .alarm(alarm)),
                    Action(id: "Timer", symbol: "timer", sheet: .timer),
                    Action(id: "Termin", symbol: "calendar.badge.plus", sheet: .event(PlannerEvent(title: "", day: today, start: TimeOfDay(min(TimeOfDay(.now).hour + 1, 23)), duration: 60))),
                    Action(id: "Einkauf", symbol: "cart.badge.plus", sheet: .shopping(nil)),
                    Action(id: "Routine", symbol: "sparkles", sheet: .routine(routine)),
                    Action(id: "Atempause", symbol: "wind", sheet: .breathing, adds: false),
                    Action(id: "Vorhaben", symbol: "checkmark.seal", sheet: .commitment(model.newCommitment())),
                    Action(id: "Vorfreude", symbol: "gift", sheet: .countdown(model.newCountdown()))]
        if model.settings.therapyEnabled {
            var s = TherapySession()
            s.day = today
            list.append(Action(id: "Therapie", symbol: "person.2", sheet: .therapy(s)))
        }
        return list
    }

    var body: some View {
        ScrollView(.horizontal) {
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    ForEach(actions) { action in
                        Button { Haptics.play(.tap); model.router.sheet = action.sheet } label: {
                            VStack(spacing: 6) {
                                Image(systemName: action.symbol).font(.title3).frame(height: 24)
                                Text(verbatim: action.id).font(.caption.weight(.medium))
                            }
                            .frame(minWidth: 68).padding(.vertical, 12).padding(.horizontal, 8)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(theme.glass.interactive(), in: .rect(cornerRadius: 20))
                        .accessibilityLabel(action.adds ? "\(action.id) hinzufügen" : action.id)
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
        .buttonStyle(.plain)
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
                }.buttonStyle(.plain)
            }
        }
        .card()
    }
}

private struct RemindersCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        let due = ReminderGrouping.sorted(model.dueTodayReminders, by: .due)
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
                .buttonStyle(.plain).disabled(r.steps.isEmpty)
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
                }.buttonStyle(.plain)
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

struct DashboardSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            Section("Sichtbar") {
                ForEach(model.settings.dashboard) { card in
                    HStack {
                        Label(card.title, systemImage: card.symbol)
                        Spacer()
                        Button("Ausblenden", systemImage: "minus.circle.fill") { model.updateSettings { $0.dashboard.removeAll { $0 == card } } }
                            .labelStyle(.iconOnly).foregroundStyle(.red).buttonStyle(.borderless)
                    }
                }
                .onMove { from, to in model.updateSettings { $0.dashboard.move(fromOffsets: from, toOffset: to) } }
            }
            let hidden = DashboardCard.allCases.filter { !model.settings.dashboard.contains($0) && ($0 != .therapy || model.settings.therapyEnabled) }
            if !hidden.isEmpty {
                Section("Weitere Karten") {
                    ForEach(hidden) { card in
                        HStack {
                            Label(card.title, systemImage: card.symbol)
                            Spacer()
                            Button("Hinzufügen", systemImage: "plus.circle.fill") { model.updateSettings { $0.dashboard.append(card) } }
                                .labelStyle(.iconOnly).foregroundStyle(.green).buttonStyle(.borderless)
                        }
                    }
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .themedForm().navigationTitle("Startseite").navigationBarTitleDisplayMode(.inline)
    }
}
