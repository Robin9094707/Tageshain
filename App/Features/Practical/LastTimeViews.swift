import SwiftUI
import TageshainCore

extension AppModel {
    /// Was am längsten überfällig ist, zuerst; Unbekanntes am Ende.
    var sortedLastTimes: [LastTime] {
        let day = today
        return lastTimes.sorted { ($0.progress(on: day) ?? -1, $1.title) > ($1.progress(on: day) ?? -1, $0.title) }
    }

    func markDone(_ item: LastTime) {
        var copy = item
        copy.mark(today)
        save(copy)
        Haptics.play(.success)
        router.toast = Toast(symbol: item.symbol, title: item.title, text: copy.rhythm.map { "Heute notiert, sonst \(LastTime.every($0))" } ?? "Heute notiert", colorHex: item.colorHex)
    }
}

private struct LastTimeRow: View {
    let item: LastTime
    @Environment(AppModel.self) private var model

    var body: some View {
        let color = Color(hex: item.colorHex), today = model.today
        let isToday = item.last == today
        HStack(spacing: 14) {
            Button { model.router.sheet = .lastTime(item) } label: {
                HStack(spacing: 14) {
                    ProgressRing(value: min(item.progress(on: today) ?? 0, 1), color: color, width: 4).frame(width: 46, height: 46)
                        .overlay { Image(systemName: item.symbol).font(.body.weight(.semibold)).foregroundStyle(color) }.accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: item.title).font(.body.weight(.semibold)).multilineTextAlignment(.leading)
                        Text(verbatim: item.ago(on: today) + (item.rhythm.map { ", sonst \(LastTime.every($0))" } ?? "")).font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }.contentShape(.rect)
            }.buttonStyle(.soft).accessibilityElement(children: .combine)
            Button { model.markDone(item) } label: {
                Image(systemName: isToday ? "checkmark.circle.fill" : "checkmark.circle").font(.title2).foregroundStyle(color).contentTransition(.symbolEffect(.replace)).frame(width: 44, height: 44).contentShape(.rect)
            }.buttonStyle(.plain).disabled(isToday).accessibilityLabel("\(item.title), heute gemacht")
        }
    }
}

struct LastTimeCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    var body: some View {
        let items = model.sortedLastTimes
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Zuletzt gemacht", symbol: "arrow.trianglehead.counterclockwise")
            ForEach(items.prefix(3)) { LastTimeRow(item: $0) }
            if items.count > 3 { Button("Alle \(items.count) anzeigen") { model.openMore(.lastTimes) }.font(.subheadline) }
        }.animation(theme.animation, value: items).card()
    }
}

struct LastTimeListView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        let items = model.sortedLastTimes
        let ideas = LastTime.suggestions.filter { s in !items.contains { $0.title == s.title } }
        List {
            if items.isEmpty {
                Section {
                    EmptyHint(title: "Wann war das noch gleich?", symbol: "arrow.trianglehead.counterclockwise", text: "Tippe, wenn du etwas gemacht hast. Tageshain merkt sich das Datum und lernt deinen üblichen Abstand, ganz ohne Mahnung.").listRowBackground(Color.clear)
                }
            } else {
                Section { ForEach(items) { item in LastTimeRow(item: item).swipeActions { Button("Löschen", systemImage: "trash", role: .destructive) { model.delete(item) } } } }
                    footer: { Text("Der Ring füllt sich, je näher dein üblicher Abstand rückt.") }
            }
            if !ideas.isEmpty {
                Section("Ideen: heute gemacht?") {
                    ForEach(ideas) { idea in
                        Button { var new = LastTime(title: idea.title, symbol: idea.symbol, colorHex: idea.colorHex); new.mark(model.today); model.save(new); Haptics.play(.added) } label: {
                            HStack(spacing: 14) { SymbolBadge(symbol: idea.symbol, color: Color(hex: idea.colorHex)); Text(verbatim: idea.title); Spacer(); Image(systemName: "plus.circle.fill").foregroundStyle(.tint) }.contentShape(.rect)
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
        .animation(theme.animation, value: items)
        .contentMargins(.bottom, 80).themedForm().navigationTitle("Zuletzt gemacht").navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .bottomTrailing) { FloatingAddButton(label: "Eintrag hinzufügen") { model.router.sheet = .lastTime(LastTime()) } }
    }
}

struct LastTimeEditor: View {
    @State var item: LastTime
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var day = Day(.now)

    private var exists: Bool { model.lastTimes.contains { $0.id == item.id } }

    var body: some View {
        EditorFrame(title: exists ? "Zuletzt gemacht" : "Neu merken", canSave: !item.title.trimmingCharacters(in: .whitespaces).isEmpty, onSave: { model.save(item) }) {
            Section { TextField("Zum Beispiel Bettwäsche gewechselt", text: $item.title).accessibilityIdentifier("title") }
            Section {
                DatePicker("Tag", selection: Binding(get: { day.date() }, set: { day = Day($0) }), in: ...Date.now, displayedComponents: .date)
                Button("Diesen Tag eintragen", systemImage: "plus.circle.fill") { withAnimation { item.mark(day) }; Haptics.play(.added) }.disabled(item.days.contains(day))
                ForEach(item.days.reversed().prefix(12), id: \.self) { d in
                    LabeledContent(GermanText.long(d), value: LastTime.ago(days: d.days(until: model.today)))
                        .swipeActions { Button("Entfernen", systemImage: "trash", role: .destructive) { withAnimation { item.remove(d) } } }
                }
            } header: { Text("Wann war es?") }
            Section {
                Toggle("Eigenen Abstand festlegen", isOn: $item.ownRhythm.isPresent(default: item.learnedRhythm ?? 14))
                if item.ownRhythm != nil { Stepper("Alle \(item.ownRhythm ?? 14) Tage", value: $item.ownRhythm.unwrapped(or: 14), in: 1...1000) }
            } footer: { Text(verbatim: item.learnedRhythm.map { "Gelernt aus deinen Einträgen: \(LastTime.every($0))." } ?? "Ab drei Einträgen erkennt Tageshain deinen üblichen Abstand selbst.") }
            Section("Darstellung") {
                SymbolField(symbol: $item.symbol)
                ColorField(title: "Farbe", hex: $item.colorHex)
            }
            if exists { Section { Button("Löschen", systemImage: "trash", role: .destructive) { model.delete(item); dismiss() } } }
        }
        .onAppear { if !exists, item.days.isEmpty { item.mark(model.today) } }
    }
}
