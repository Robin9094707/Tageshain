import SwiftUI
import TageshainCore

extension View {
    /// Im einfachen Modus mindestens eine große Schrift; wer in iOS noch größer eingestellt hat, behält das.
    @ViewBuilder
    func simpleSize(_ isOn: Bool) -> some View { dynamicTypeSize((isOn ? DynamicTypeSize.xxLarge : .xSmall)...) }
}

/// Schaltet in Formularen des einfachen Modus die übrigen Felder ein.
struct MoreOptionsButton: View {
    @Binding var showsAll: Bool
    var body: some View {
        Section { Button("Weitere Einstellungen", systemImage: "slider.horizontal.3") { Haptics.play(.tap); withAnimation { showsAll = true } } }
    }
}

struct SimpleModeSection: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { model.settings.simpleMode }, set: { on in
                model.updateSettings { $0.simpleMode = on }
                model.router.plannerDay = model.today
                Haptics.play(.toggle)
            })) { Label("Einfacher Modus", systemImage: "textformat.size.larger") }.accessibilityIdentifier("simple-mode")
        } footer: { Text("Nur das Wichtigste, groß und übersichtlich. Alle Einträge und Einstellungen bleiben erhalten und sind nach dem Ausschalten wieder da.") }
    }
}

/// „Mehr“ im einfachen Modus.
struct SimpleMoreSections: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if model.settings.therapyEnabled { Section { NavigationLink(value: MoreTarget.therapy) { Label("Therapie", systemImage: "person.2") } } }
        Section("Einstellungen") {
            NavigationLink { AppearanceView() } label: { Label("Farben und Aussehen", systemImage: "paintpalette") }
            NavigationLink { NotificationSettingsView() } label: { Label("Mitteilungen", systemImage: "bell.badge") }
            NavigationLink { PermissionsView() } label: { Label("Berechtigungen", systemImage: "hand.raised") }
            NavigationLink { PrivacyView() } label: { Label("Datenschutz & Sicherung", systemImage: "lock.shield") }
            NavigationLink { AboutView() } label: { Label("Über Tageshain", systemImage: "info.circle") }
        }
        if !model.settings.therapyEnabled { Section { TherapyToggle() } }
        SimpleModeSection()
    }
}

/// Vereinfachter Tag: ein Eintrag je Zeile, große Schrift, große Knöpfe.
struct SimpleTodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var knownToday = Day(.now)
    @Environment(\.theme) private var theme

    var body: some View {
        let day = model.router.plannerDay, today = model.today
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    dayPicker(day)
                    TimelineView(.everyMinute) { context in
                        content(day, isToday: day == today, now: TimeOfDay(context.date).minutes)
                    }
                    .id(day).transition(.opacity)
                }
                .padding(.horizontal).padding(.bottom, 16)
                .animation(theme.animation, value: day)
            }
            .themedBackground()
            // Breit und unten statt schwebend, damit nichts verdeckt wird.
            .safeAreaInset(edge: .bottom) {
                Button { Haptics.play(.tap); model.router.isAdding = true } label: { Label("Hinzufügen", systemImage: "plus").font(.title3.bold()).frame(maxWidth: .infinity) }
                    .buttonStyle(.glassProminent).controlSize(.extraLarge).padding(.horizontal).padding(.bottom, 10)
                    .opacity(model.router.isAdding ? 0 : 1).accessibilityIdentifier("add")
            }
            .navigationTitle("Mein Tag").navigationBarTitleDisplayMode(.inline)
        }
        .onChange(of: phase) { _, new in if new == .active { followToday() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in Task { @MainActor in followToday() } }
    }

    /// Nach Mitternacht steht die Ansicht wieder bei heute und nicht beim gestrigen Tag.
    private func followToday() {
        if model.router.plannerDay == knownToday { model.router.plannerDay = model.today }
        knownToday = model.today
    }

    private var header: some View {
        TimelineView(.everyMinute) { context in
            let hour = Sky.hour(of: context.date)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: model.greeting(at: context.date)).font(.headline)
                Text(verbatim: TimeOfDay(context.date).text).font(.system(size: 60, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                Text(verbatim: "\(GermanText.weekday(model.today.weekday)), \(GermanText.dayMonth(model.today))").font(.title3.weight(.semibold))
            }
            .foregroundStyle(Sky.text(hour)).shadow(color: .black.opacity(Sky.isDark(hour) ? 0.3 : 0), radius: 4)
            .padding(20).frame(maxWidth: .infinity, minHeight: 190, alignment: .topLeading)
            .background { Landscape(hour: hour, accent: theme.accent(at: hour), hills: 0.14, travels: true, showsTrees: false) }
            .clipShape(.rect(cornerRadius: 30, style: .continuous))
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .accessibilityElement(children: .combine)
        }
    }

    private func dayPicker(_ day: Day) -> some View {
        HStack(spacing: 12) {
            step("chevron.left", "Einen Tag zurück", -1)
            Button { Haptics.play(.tap); model.router.plannerDay = model.today } label: {
                VStack(spacing: 0) {
                    Text(verbatim: GermanText.relative(day, today: model.today)).font(.title3.bold())
                    Text(verbatim: day == model.today ? "Dein Tag" : "Zurück zu heute").font(.footnote).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, minHeight: 56).contentShape(.rect)
            }.buttonStyle(.plain).allowsHitTesting(day != model.today)
            step("chevron.right", "Einen Tag weiter", 1)
        }
    }

    private func step(_ symbol: String, _ label: LocalizedStringKey, _ offset: Int) -> some View {
        Button { Haptics.play(.selection); model.router.plannerDay = model.router.plannerDay.adding(offset) } label: { Image(systemName: symbol).font(.title2.bold()).frame(width: 58, height: 58) }
            .buttonStyle(.plain).glassEffect(theme.glass.interactive(), in: .circle).accessibilityLabel(label)
    }

    @ViewBuilder
    private func content(_ day: Day, isToday: Bool, now: Int) -> some View {
        let items = model.timeline(on: day)
        let overdue = isToday ? model.dueTodayReminders.filter { ($0.dueDay ?? model.today) < model.today } : []
        let allDay = items.filter { $0.start == nil }
        let timed = items.filter { $0.start != nil }
        let next = isToday ? timed.first { !$0.isDone && max($0.end, $0.start!) >= now } : nil
        VStack(alignment: .leading, spacing: 12) {
            if !overdue.isEmpty {
                title("Noch offen")
                ForEach(overdue) { r in
                    SimpleRow(item: TimelineItem(source: .reminder, sourceID: r.id, title: r.title, symbol: r.symbol, colorHex: r.colorHex), day: day, label: "Seit \(GermanText.relative(r.dueDay ?? day, today: model.today))", isNext: false)
                }
            }
            if !allDay.isEmpty {
                title(isToday ? "Heute, ohne Uhrzeit" : "Ohne Uhrzeit")
                ForEach(allDay) { SimpleRow(item: $0, day: day, label: nil, isNext: false) }
            }
            // Heute steht oben, was noch kommt; Vergangenes folgt darunter.
            let past = isToday ? timed.filter { max($0.end, $0.start!) < now || $0.isDone } : []
            let coming = timed.filter { item in !past.contains { $0.id == item.id } }
            if !coming.isEmpty {
                title(isToday ? "Jetzt und später" : "Nach Uhrzeit")
                ForEach(coming) { item in SimpleRow(item: item, day: day, label: nil, isNext: item.id == next?.id, isRunning: isToday && item.start! <= now) }
            }
            if !past.isEmpty {
                title("Vorhin")
                ForEach(past) { SimpleRow(item: $0, day: day, label: nil, isNext: false).opacity(0.8) }
            }
            if items.isEmpty && overdue.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "sun.max.fill").font(.system(size: 44)).foregroundStyle(theme.accent).accessibilityHidden(true)
                    Text("Nichts geplant").font(.title2.bold())
                    Text("Tippe unten auf „Hinzufügen“, um etwas einzutragen.").font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity).padding(.vertical, 16).card()
            }
        }
        .animation(theme.animation, value: items)
    }

    private func title(_ text: LocalizedStringKey) -> some View { Text(text).font(.title3.bold()).padding(.top, 6).accessibilityAddTraits(.isHeader) }
}

private struct SimpleRow: View {
    let item: TimelineItem
    let day: Day
    /// Ersetzt die Uhrzeit.
    let label: String?
    let isNext: Bool
    var isRunning = false
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        let color = Color(hex: model.colorHex(for: item))
        HStack(spacing: 14) {
            Button { model.open(item, on: day) } label: {
                HStack(spacing: 14) {
                    Image(systemName: item.symbol).font(.title2.weight(.semibold)).foregroundStyle(.white).frame(width: 52, height: 52).background(color.gradient, in: .circle).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        if isNext { Text(verbatim: isRunning ? "Jetzt" : "Als Nächstes").font(.footnote.weight(.bold)).foregroundStyle(theme.accent) }
                        if let label { Text(verbatim: label).font(.subheadline.weight(.semibold)).foregroundStyle(.orange) }
                        else if item.start != nil { Text(verbatim: "\(TimeOfDay(minutes: item.start!).text) Uhr").font(.title3.weight(.bold)).monospacedDigit() }
                        Text(verbatim: item.title).font(.title3).strikethrough(item.isDone).foregroundStyle(item.isDone ? .secondary : .primary).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                }.contentShape(.rect)
            }.buttonStyle(.soft).accessibilityElement(children: .combine)
            if canCheck {
                Button { toggle() } label: {
                    Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle").font(.system(size: 38)).foregroundStyle(item.isDone ? color : .secondary).contentTransition(.symbolEffect(.replace)).frame(width: 54, height: 54).contentShape(.rect)
                }.buttonStyle(.plain).accessibilityLabel(item.isDone ? "\(item.title) wieder öffnen" : "\(item.title) erledigen")
            }
        }
        .card()
        .overlay { if isNext { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(theme.accent, lineWidth: 2.5) } }
    }

    private var canCheck: Bool {
        switch item.source {
        // Künftige Wiederholungen lassen sich nicht vorab abhaken, sonst würde der falsche Tag erledigt.
        case .reminder: day == model.today || (day < model.today && !(isSeries && item.isDone))
        case .event: true
        case .commitment: !item.isDone && day <= model.today
        default: false
        }
    }

    private var isSeries: Bool { model.reminders.first { $0.id == item.sourceID }?.recurrence.repeats ?? false }

    private func toggle() {
        switch item.source {
        case .reminder:
            guard let r = model.reminders.first(where: { $0.id == item.sourceID }) else { return }
            guard item.isDone else { return model.complete(r) }
            guard r.recurrence.repeats else { return model.reopen(r) }
            // Eine Serie steht nach dem Abhaken schon beim nächsten Mal; versehentliches Tippen holt sie zurück.
            var back = r
            back.reopen()
            back.dueDay = day
            model.save(back)
            Haptics.play(.tap)
        case .event:
            guard var e = model.events.first(where: { $0.id == item.sourceID }) else { return }
            if item.isDone { e.completedDays.remove(day); Haptics.play(.tap) } else { e.completedDays.insert(day); Haptics.play(.success) }
            model.save(e)
        case .commitment: model.router.preview = ContentTarget(kind: .commitment, id: item.sourceID, day: day)
        default: break
        }
    }
}
