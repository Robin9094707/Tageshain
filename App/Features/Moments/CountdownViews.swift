import SwiftUI
import TageshainCore

extension AppModel {
    /// Kommende Tage zur Vorfreude, der nächste zuerst.
    var upcomingCountdowns: [(item: Countdown, day: Day)] {
        countdowns.compactMap { c in c.next(from: today).map { (c, $0) } }.sorted { ($0.1, $0.0.title) < ($1.1, $1.0.title) }
    }

    func newCountdown() -> Countdown {
        var c = Countdown()
        c.day = today.adding(7)
        return c
    }
}

struct CountdownCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let items = model.upcomingCountdowns
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                CardHeader(title: "Vorfreude", symbol: "gift.fill")
                Spacer()
                Button("Vorfreude hinzufügen", systemImage: "plus.circle.fill") { model.router.sheet = .countdown(model.newCountdown()) }.labelStyle(.iconOnly).font(.title3)
            }
            if items.isEmpty { Text("Worauf freust du dich? Trag einen schönen Tag ein.").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(items.prefix(3), id: \.item.id) { entry in
                Button { model.router.sheet = .countdown(entry.item) } label: { CountdownRow(item: entry.item, day: entry.day) }.buttonStyle(.plain)
            }
        }.card()
    }
}

struct CountdownRow: View {
    let item: Countdown
    let day: Day
    @Environment(AppModel.self) private var model

    var body: some View {
        let days = model.today.days(until: day)
        let color = Color(hex: item.colorHex)
        HStack(spacing: 14) {
            VStack(spacing: 0) {
                if days == 0 { Image(systemName: "party.popper.fill").font(.title2) } else {
                    Text(verbatim: "\(days)").font(.system(.title2, design: .rounded, weight: .bold)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                    Text(verbatim: days == 1 ? "Tag" : "Tage").font(.caption2.weight(.medium))
                }
            }
            .foregroundStyle(.white).padding(4).frame(width: 58, height: 58)
            .background(color.gradient, in: .rect(cornerRadius: 18, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: item.title).font(.body.weight(.semibold)).lineLimit(2)
                Text(verbatim: "\(GermanText.weekday(day.weekday)), \(GermanText.dayMonth(day))").font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: item.symbol).font(.title3).foregroundStyle(color).accessibilityHidden(true)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(item.title), \(Countdown.text(days: days))").accessibilityAddTraits(.isButton)
    }
}

struct CountdownListView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let upcoming = model.upcomingCountdowns
        let past = model.countdowns.filter { $0.next(from: model.today) == nil }.sorted { $0.day > $1.day }
        Group {
            if model.countdowns.isEmpty {
                EmptyHint(title: "Worauf freust du dich?", symbol: "gift", text: "Urlaub, Geburtstag oder Konzert: Tageshain zählt die Tage für dich.", actionTitle: "Ersten Tag eintragen") { model.router.sheet = .countdown(model.newCountdown()) }.frame(maxHeight: .infinity)
            } else {
                List {
                    ForEach(upcoming, id: \.item.id) { entry in
                        Button { model.router.sheet = .countdown(entry.item) } label: { CountdownRow(item: entry.item, day: entry.day) }.buttonStyle(.plain)
                    }.onDelete { offsets in model.delete(offsets.map { upcoming[$0].item }) }
                    if !past.isEmpty {
                        Section("Schöne Erinnerungen") {
                            ForEach(past) { c in
                                Button { model.router.sheet = .countdown(c) } label: { LabeledContent { Text(verbatim: "\(GermanText.dayMonth(c.day)) \(c.day.year)") } label: { Label(c.title, systemImage: c.symbol) } }.buttonStyle(.plain)
                            }.onDelete { offsets in model.delete(offsets.map { past[$0] }) }
                        }
                    }
                }.scrollContentBackground(.hidden).contentMargins(.bottom, 80)
                    .overlay(alignment: .bottomTrailing) { FloatingAddButton(label: "Vorfreude hinzufügen") { model.router.sheet = .countdown(model.newCountdown()) } }
            }
        }
        .frame(maxWidth: .infinity).themedBackground().navigationTitle("Vorfreude").navigationBarTitleDisplayMode(.inline)
    }
}

struct CountdownEditor: View {
    @State var item: Countdown
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        EditorFrame(title: "Vorfreude", canSave: !item.title.trimmingCharacters(in: .whitespaces).isEmpty, onSave: { model.save(item) }) {
            Section {
                TextField("Worauf freust du dich?", text: $item.title).accessibilityIdentifier("title")
                DayField(title: "Datum", day: $item.day)
                Toggle("Jedes Jahr", isOn: $item.repeatsYearly)
            } footer: { if let next = item.next(from: model.today) { Text(verbatim: Countdown.text(days: model.today.days(until: next))) } else { Text("Dieser Tag liegt in der Vergangenheit.") } }
            Section {
                ColorField(title: "Farbe", hex: $item.colorHex)
                SymbolField(symbol: $item.symbol)
            }
            if model.countdowns.contains(where: { $0.id == item.id }) {
                Section { Button("Löschen", systemImage: "trash", role: .destructive) { model.delete(item); dismiss() } }
            }
        }
    }
}
