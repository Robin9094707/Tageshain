import SwiftUI
import TageshainCore

extension AppModel {
    /// Abends, solange der Tag noch nicht abgeschlossen ist.
    var offersEvening: Bool { TimeOfDay(.now) >= settings.eveningFrom && settings.eveningDoneDay != today }

    var eveningOutlook: EveningOutlook { EveningOutlook(items: timeline(on: today.adding(1)), tomorrow: today.adding(1)) }
}

struct EveningCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        let outlook = model.eveningOutlook, open = model.dueTodayReminders.count
        Button { Haptics.play(.tap); model.router.sheet = .evening } label: {
            HStack(spacing: 16) {
                Image(systemName: "moon.stars.fill").font(.title2).frame(width: 50, height: 50).background(.white.opacity(0.18), in: .circle).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Abendblick").font(.headline)
                    Text(verbatim: open == 0 ? "Für heute ist alles getan." : open == 1 ? "Eine Sache ist noch offen." : "\(open) Dinge sind noch offen.").font(.subheadline)
                    Text(verbatim: outlook.first.map { "Morgen ab \(TimeOfDay(minutes: $0.start ?? 0).text): \($0.title)" } ?? "Morgen ist nichts mit Uhrzeit geplant.").font(.subheadline).opacity(0.85)
                }.multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).opacity(0.7)
            }
            .foregroundStyle(.white).padding(theme.padding).frame(maxWidth: .infinity, alignment: .leading)
            .background { Landscape(hour: 22.5, accent: theme.accent(at: 22.5), hills: 0.3, rise: 0, travels: true, showsTrees: false).overlay(.black.opacity(0.25)) }
            .clipShape(.rect(cornerRadius: 24, style: .continuous))
        }.buttonStyle(.soft).accessibilityElement(children: .combine)
    }
}

/// In einer Minute den Tag abschließen und beruhigt schlafen gehen.
struct EveningView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let outlook = model.eveningOutlook
        let open = ReminderGrouping.sorted(model.dueTodayReminders, by: .due)
        let tomorrow = model.timeline(on: outlook.tomorrow)
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    hero(open.count)
                    today(open)
                    morning(outlook, tomorrow)
                    Button {
                        model.updateSettings { $0.eveningDoneDay = model.today }
                        Haptics.play(.success)
                        dismiss()
                        model.router.toast = Toast(symbol: "moon.stars.fill", title: "Gute Nacht", text: "Morgen ist vorbereitet.", colorHex: "#6C63C7")
                    } label: { Label("Tag abschließen", systemImage: "moon.zzz.fill").fontWeight(.semibold).frame(maxWidth: .infinity) }
                        .buttonStyle(.glassProminent).controlSize(.extraLarge).accessibilityIdentifier("evening-done")
                }.padding()
            }
            .themedBackground().navigationTitle("Abendblick").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { dismiss() } } }
            .animation(theme.animation, value: open.map(\.id)).animation(theme.animation, value: outlook)
        }
    }

    private func hero(_ open: Int) -> some View {
        let done = model.completedTodayCount
        return VStack(alignment: .leading, spacing: 4) {
            Text(open == 0 ? "Geschafft für heute" : "Fast geschafft").font(.system(.title, design: .rounded, weight: .bold))
            Text(verbatim: done == 0 ? "Auch ein ruhiger Tag ist ein guter Tag." : done == 1 ? "Eine Sache hast du heute erledigt." : "\(done) Dinge hast du heute erledigt.").font(.subheadline.weight(.medium)).opacity(0.9).frame(maxWidth: 200, alignment: .leading)
        }
        .foregroundStyle(.white).padding(20).frame(maxWidth: .infinity, minHeight: 170, alignment: .topLeading)
        .background { Landscape(hour: 23, accent: theme.accent(at: 23), hills: 0.32, travels: true) }
        .clipShape(.rect(cornerRadius: 28, style: .continuous)).accessibilityElement(children: .combine)
    }

    private func today(_ open: [Reminder]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            CardHeader(title: "Noch offen", symbol: "checklist")
            if open.isEmpty { Text("Nichts mehr. Du kannst abschalten.").foregroundStyle(.secondary) }
            ForEach(open) { r in
                HStack(spacing: 12) {
                    Button { model.complete(r) } label: { Image(systemName: "circle").font(.title2).foregroundStyle(model.color(for: r)).frame(width: 40, height: 44).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel("\(r.title) erledigen")
                    Text(verbatim: r.title).frame(maxWidth: .infinity, alignment: .leading)
                    Button("Morgen") { Haptics.play(.tap); model.moveToTomorrow([r]) }.font(.subheadline.weight(.semibold)).buttonStyle(.bordered).buttonBorderShape(.capsule).accessibilityLabel("\(r.title) auf morgen verschieben")
                }
            }
            if open.count > 1 { Button("Alles auf morgen", systemImage: "arrow.right.circle") { Haptics.play(.success); model.moveToTomorrow(open) }.font(.subheadline.weight(.semibold)) }
        }.card()
    }

    private func morning(_ outlook: EveningOutlook, _ items: [TimelineItem]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            CardHeader(title: "Morgen", symbol: "sunrise.fill")
            let entries = items.filter { $0.source != .alarm }
            if entries.isEmpty { Text("Noch nichts geplant.").foregroundStyle(.secondary) }
            ForEach(entries.prefix(5)) { i in
                HStack(spacing: 12) {
                    SymbolBadge(symbol: i.symbol, color: Color(hex: model.colorHex(for: i)))
                    Text(verbatim: i.title).frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: i.start.map { TimeOfDay(minutes: $0).text } ?? "Ganztägig").foregroundStyle(.secondary).monospacedDigit()
                }.accessibilityElement(children: .combine)
            }
            if entries.count > 5 { Text(verbatim: "und \(entries.count - 5) weitere").font(.footnote).foregroundStyle(.secondary) }
            Divider()
            if let time = outlook.suggestedAlarm {
                Text(verbatim: outlook.alarm == nil ? "Für morgen ist noch kein Wecker gestellt." : "Dein Wecker klingelt erst um \(outlook.alarm!.text) Uhr.").font(.subheadline)
                Button("Wecker auf \(time.text) Uhr stellen", systemImage: "alarm") { setAlarm(time, outlook.tomorrow) }.fontWeight(.semibold).buttonStyle(.glass).accessibilityIdentifier("evening-alarm")
            } else {
                Label(outlook.alarm.map { "Wecker um \($0.text) Uhr" } ?? "Kein Wecker nötig", systemImage: outlook.alarm == nil ? "moon.zzz" : "alarm.fill").font(.subheadline.weight(.semibold))
            }
        }.card()
    }

    private func setAlarm(_ time: TimeOfDay, _ day: Day) {
        var alarm = AlarmDefinition(name: "Aufstehen", time: time)
        alarm.onceDay = day
        alarm.isTemporary = true
        model.save(alarm)
        Haptics.play(.added)
        Task { await model.alarmService.requestAuthorization(); await model.syncNow() }
    }
}
