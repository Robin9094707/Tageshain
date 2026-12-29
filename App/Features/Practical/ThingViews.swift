import SwiftUI
import TageshainCore

struct ThingListView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var query = ""

    var body: some View {
        let found = model.things.filter { $0.matches(query) }.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        let lent = found.filter(\.isLent), home = found.filter { !$0.isLent }
        Group {
            if model.things.isEmpty {
                EmptyHint(title: "Wo habe ich das hingelegt?", symbol: "shippingbox", text: "Notiere mit oder ohne Bild, wo Reisepass, Ersatzschlüssel oder Ladekabel liegen, und wem du etwas geliehen hast.", actionTitle: "Ersten Gegenstand merken", action: add).frame(maxHeight: .infinity)
            } else {
                List {
                    if found.isEmpty { ContentUnavailableView.search(text: query).listRowBackground(Color.clear) }
                    if !lent.isEmpty { Section("Verliehen") { ForEach(lent) { row($0) } } }
                    if !home.isEmpty { Section(lent.isEmpty ? "" : "Zu Hause") { ForEach(home) { row($0) } } }
                }
                .scrollContentBackground(.hidden).contentMargins(.bottom, 80).animation(theme.animation, value: found.map(\.id))
                .searchable(text: $query, prompt: "Was suchst du?")
                .overlay(alignment: .bottomTrailing) { FloatingAddButton(label: "Gegenstand hinzufügen", action: add) }
            }
        }.frame(maxWidth: .infinity).themedBackground().navigationTitle("Wo liegt’s?").navigationBarTitleDisplayMode(.inline)
    }

    private func add() { model.router.sheet = .storedThing(StoredThing()) }

    private func row(_ t: StoredThing) -> some View {
        Button { model.router.sheet = .storedThing(t) } label: {
            HStack(spacing: 14) {
                if let photo = model.photo(t.photoID) { FocusedPhoto(image: photo, crop: t.crop).frame(width: 58, height: 58).clipShape(.rect(cornerRadius: 16, style: .continuous)) } else {
                    Image(systemName: t.symbol).font(.title2).foregroundStyle(Color(hex: t.colorHex)).frame(width: 58, height: 58).background(Color(hex: t.colorHex).opacity(0.16), in: .rect(cornerRadius: 16, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: t.title).font(.headline)
                    if t.isLent {
                        Text(verbatim: "Bei \(t.lentTo)" + (t.lentDay.map { ", seit \(GermanText.dayMonth($0))" } ?? "")).font(.subheadline).foregroundStyle(.orange)
                    } else { Text(verbatim: t.place.isEmpty ? "Noch kein Ort" : t.place).font(.subheadline).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 0)
            }.contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityElement(children: .combine)
        .swipeActions { Button("Löschen", systemImage: "trash", role: .destructive) { model.remove(t) } }
        .swipeActions(edge: .leading) { if t.isLent { Button("Zurück", systemImage: "arrow.uturn.backward") { var back = t; back.lentTo = ""; model.save(back, photo: nil); Haptics.play(.success) }.tint(.green) } }
    }
}

struct ThingEditor: View {
    @State var item: StoredThing
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: StoredPhoto?

    private var exists: Bool { model.things.contains { $0.id == item.id } }

    var body: some View {
        let places = Array(Set(model.things.map(\.place).filter { !$0.isEmpty && $0 != item.place })).sorted().prefix(8)
        EditorFrame(title: exists ? "Wo liegt’s?" : "Gegenstand merken", canSave: !item.title.trimmingCharacters(in: .whitespaces).isEmpty, onSave: { model.save(item, photo: draft) }) {
            if let photo = model.photo(item.photoID) {
                Section { FocusedPhoto(image: photo, crop: item.crop).frame(height: 200).listRowInsets(EdgeInsets()) }
            }
            Section {
                TextField("Was ist es?", text: $item.title).accessibilityIdentifier("title")
                TextField("Wo liegt es?", text: $item.place).accessibilityIdentifier("place")
                if !places.isEmpty {
                    ScrollView(.horizontal) { HStack { ForEach(places, id: \.self) { p in Button(p) { item.place = p; Haptics.play(.selection) }.buttonStyle(.bordered).buttonBorderShape(.capsule) } } }.scrollIndicators(.hidden)
                }
                TextField("Notiz", text: $item.note, axis: .vertical)
            }
            Section("Bild") { PhotoField(photoID: $item.photoID, crop: $item.crop, draft: $draft, frames: [CropFrame(title: "Bild", size: CGSize(width: 362, height: 200))]) }
            Section {
                TextField("Verliehen an", text: $item.lentTo)
                if let day = item.lentDay, item.isLent { LabeledContent("Seit", value: GermanText.long(day)) }
            } footer: { Text("Leer lassen, wenn es bei dir ist.") }
            if !item.formerPlaces.isEmpty { Section("Lag früher hier") { ForEach(item.formerPlaces, id: \.self) { Text(verbatim: $0).foregroundStyle(.secondary) } } }
            Section("Darstellung") {
                SymbolField(symbol: $item.symbol)
                ColorField(title: "Farbe", hex: $item.colorHex)
            }
            if exists { Section { Button("Löschen", systemImage: "trash", role: .destructive) { model.remove(item); dismiss() } } }
        }
    }
}
