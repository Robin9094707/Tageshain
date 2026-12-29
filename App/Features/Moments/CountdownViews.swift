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
        c.startDay = today
        return c
    }
}

struct CountdownCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let items = model.upcomingCountdowns
        VStack(alignment: .leading, spacing: 14) {
            CardHeader(title: "Vorfreude", symbol: "gift.fill")
            if items.isEmpty { Text("Worauf freust du dich? Trag einen schönen Tag ein.").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(items.prefix(3), id: \.item.id) { CountdownButton(item: $0.item, day: $0.day) }
        }.card()
    }
}

/// Mit eigenem Bild als große Kachel, sonst als Zeile.
struct CountdownButton: View {
    let item: Countdown
    let day: Day
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { Haptics.play(.tap); model.router.sheet = .countdown(item) } label: {
            if let photo = model.photo(item.photoID) { CountdownTile(item: item, photo: photo) } else { CountdownRow(item: item, day: day) }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(item.title), \(Countdown.text(days: model.today.days(until: day)))").accessibilityAddTraits(.isButton)
    }
}

struct CountdownTile: View {
    let item: Countdown
    let photo: UIImage?
    var body: some View {
        TimelineView(.everyMinute) { context in
            CountdownForeground(countdown: item, date: context.date, isWide: true).padding(16)
        }
        .frame(maxWidth: .infinity).frame(height: 168)
        .background { CountdownBackground(countdown: item, photo: photo) }
        .clipShape(.rect(cornerRadius: 24, style: .continuous)).contentShape(.rect)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

struct CountdownRow: View {
    let item: Countdown
    let day: Day

    var body: some View {
        let color = Color(hex: item.colorHex)
        TimelineView(.everyMinute) { context in
            let face = item.display(now: context.date)
            HStack(spacing: 14) {
                VStack(spacing: 0) {
                    if let face, face.value != "0" {
                        Text(verbatim: face.value).font(.system(.title2, design: .rounded, weight: .bold)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1).contentTransition(.numericText())
                        Text(verbatim: face.label.split(separator: ",").first.map(String.init) ?? "").font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.6)
                    } else { Image(systemName: "party.popper.fill").font(.title2) }
                }
                .foregroundStyle(.white).padding(4).frame(width: 58, height: 58)
                .background(color.gradient, in: .rect(cornerRadius: 18, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: item.title).font(.body.weight(.semibold)).lineLimit(2)
                    Text(verbatim: "\(GermanText.weekday(day.weekday)), \(GermanText.dayMonth(day))" + (item.time.map { ", \($0.text) Uhr" } ?? "")).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: item.symbol).font(.title3).foregroundStyle(color)
            }
        }.contentShape(.rect)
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
                        Section { CountdownButton(item: entry.item, day: entry.day).listRowInsets(entry.item.photoID == nil ? nil : EdgeInsets()) }
                    }.onDelete { offsets in offsets.map { upcoming[$0].item }.forEach(model.remove) }
                    if !past.isEmpty {
                        Section("Schöne Erinnerungen") {
                            ForEach(past) { c in
                                Button { model.router.sheet = .countdown(c) } label: { LabeledContent { Text(verbatim: "\(GermanText.dayMonth(c.day)) \(c.day.year)") } label: { Label(c.title, systemImage: c.symbol) } }.buttonStyle(.plain)
                            }.onDelete { offsets in offsets.map { past[$0] }.forEach(model.remove) }
                        }
                    }
                }.listSectionSpacing(12).scrollContentBackground(.hidden).contentMargins(.bottom, 80)
                    .overlay(alignment: .bottomTrailing) { FloatingAddButton(label: "Vorfreude hinzufügen") { model.router.sheet = .countdown(model.newCountdown()) } }
            }
        }
        .frame(maxWidth: .infinity).themedBackground().navigationTitle("Vorfreude").navigationBarTitleDisplayMode(.inline)
    }
}

struct CountdownEditor: View {
    @State var item: Countdown
    @State private var draft: StoredPhoto?
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    private var preview: Countdown {
        var c = item
        if c.title.isEmpty { c.title = "Dein schöner Tag" }
        return c
    }

    var body: some View {
        EditorFrame(title: "Vorfreude", canSave: !item.title.trimmingCharacters(in: .whitespaces).isEmpty, onSave: { model.save(item, photo: draft); if item.notifies { Task { await model.notifications.requestAuthorization(); model.scheduleSync() } } }) {
            Section { CountdownTile(item: preview, photo: model.photo(item.photoID)).listRowInsets(EdgeInsets()).animation(theme.animation, value: item).accessibilityElement(children: .combine) }
            Section {
                TextField("Worauf freust du dich?", text: $item.title).accessibilityIdentifier("title")
                DayField(title: "Datum", day: $item.day)
                OptionalTimeField(title: "Mit Uhrzeit", time: $item.time, fallback: TimeOfDay(18))
                Toggle("Jedes Jahr", isOn: $item.repeatsYearly)
            } footer: { if let next = item.next(from: model.today) { Text(verbatim: Countdown.text(days: model.today.days(until: next))) } else { Text("Dieser Tag liegt in der Vergangenheit.") } }
            Section {
                PhotoField(photoID: $item.photoID, crop: $item.crop, draft: $draft, frames: [("In der App", CGSize(width: 362, height: 168)), ("Widget klein", WidgetSize.small.points), ("Widget breit", WidgetSize.medium.points)].map { title, size in
                    CropFrame(title: title, size: size, face: AnyView(CountdownBackground.shade.overlay { CountdownForeground(countdown: preview, date: .now, isWide: size.width > 200).padding(16) }))
                })
                ColorField(title: "Farbe", hex: $item.colorHex)
                SymbolField(symbol: $item.symbol)
                Picker("Zählen in", selection: $item.unit) { ForEach(Countdown.Unit.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }
            } header: { Text("Darstellung") } footer: { Text("Dein Bild wird verkleinert und ohne Aufnahmeort gespeichert. Es verlässt dein iPhone nicht.") }
            Section { Toggle("Am Vortag und am Tag erinnern", isOn: $item.notifies) } footer: { Text("Auf dem Home-Bildschirm zeigst du diesen Tag mit dem Widget „Countdown“.") }
            if model.countdowns.contains(where: { $0.id == item.id }) {
                Section { Button("Löschen", systemImage: "trash", role: .destructive) { model.remove(item); dismiss() } }
            }
        }
    }
}
