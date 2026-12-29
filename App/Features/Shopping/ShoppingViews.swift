import SwiftUI
import TageshainCore

enum Money {
    static func text(_ cents: Int) -> String { (Decimal(cents) / 100).formatted(.currency(code: "EUR").locale(Locale(identifier: "de_DE"))) }
}

struct ShoppingListsView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: ShoppingList?
    @State private var showsArchive = false

    var body: some View {
        let lists = model.shoppingLists.filter { $0.isArchived == showsArchive }
        Group {
            if lists.isEmpty {
                EmptyHint(title: showsArchive ? "Archiv ist leer" : "Keine Einkaufsliste", symbol: "cart", text: showsArchive ? "Archivierte Listen erscheinen hier." : "Lege eine Liste an und füge mehrere Artikel auf einmal hinzu.").frame(maxHeight: .infinity)
            } else {
                List(lists) { list in
                    NavigationLink { ShoppingListView(listID: list.id) } label: {
                        HStack(spacing: 14) {
                            ProgressRing(value: list.progress, color: Color(hex: list.colorHex), width: 5).frame(width: 40, height: 40).overlay { Image(systemName: list.symbol).font(.caption).foregroundStyle(Color(hex: list.colorHex)) }
                            VStack(alignment: .leading) {
                                Text(verbatim: list.name).font(.headline)
                                Text(verbatim: list.openItems.isEmpty ? "Alles erledigt" : "\(list.openItems.count) offen").font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if list.estimatedTotal > 0 { Text(verbatim: Money.text(list.estimatedTotal)).font(.subheadline).foregroundStyle(.secondary) }
                        }
                    }
                    .swipeActions {
                        Button("Löschen", systemImage: "trash", role: .destructive) { model.delete(list) }
                        Button(list.isArchived ? "Zurückholen" : "Archivieren", systemImage: "archivebox") { var c = list; c.isArchived.toggle(); model.save(c) }.tint(.gray)
                        Button("Bearbeiten", systemImage: "pencil") { editing = list }.tint(.blue)
                    }
                }.scrollContentBackground(.hidden).contentMargins(.bottom, 80)
            }
        }
        .overlay(alignment: .bottomTrailing) { FloatingAddButton(label: "Einkaufsliste hinzufügen") { var l = ShoppingList(name: ""); l.createdAt = .now; editing = l } }
        .toolbar { ToolbarItem { Button(showsArchive ? "Aktive Listen" : "Archiv", systemImage: showsArchive ? "cart" : "archivebox") { showsArchive.toggle() } } }
        .sheet(item: $editing) { ShoppingListEditor(list: $0) }
    }
}

struct ShoppingListEditor: View {
    @State var list: ShoppingList
    @Environment(AppModel.self) private var model
    var body: some View {
        EditorFrame(title: "Einkaufsliste", canSave: !list.name.trimmingCharacters(in: .whitespaces).isEmpty, onSave: { model.save(list) }) {
            TextField("Name", text: $list.name).accessibilityIdentifier("title")
            SymbolField(symbol: $list.symbol)
            ColorField(title: "Farbe", hex: $list.colorHex)
        }
    }
}

struct ShoppingListView: View {
    let listID: UUID
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var input = ""
    @State private var editing: ShoppingItem?
    @State private var groups = true
    @FocusState private var isFocused: Bool

    var body: some View {
        if let list = model.shoppingLists.first(where: { $0.id == listID }) {
            List {
                if list.items.isEmpty { Text("Tippe unten zum Beispiel „Milch, Brot, 2 Äpfel und 6 Eier“.").foregroundStyle(.secondary) }
                if groups {
                    ForEach(ShoppingCategory.allCases) { category in
                        let items = list.openItems.filter { $0.category == category }
                        if !items.isEmpty { Section { ForEach(items) { row($0) } } header: { Label(category.title, systemImage: category.symbol) } }
                    }
                } else if !list.openItems.isEmpty {
                    Section("Eigene Reihenfolge") {
                        ForEach(list.openItems) { row($0) }.onMove { from, to in
                            change { l in
                                var open = l.openItems
                                open.move(fromOffsets: from, toOffset: to)
                                l.items = open + l.items.filter(\.isDone)
                            }
                        }
                    }
                }
                let done = list.items.filter(\.isDone)
                if !done.isEmpty {
                    Section {
                        ForEach(done) { row($0) }
                    } header: {
                        HStack {
                            Text("Im Wagen")
                            Spacer()
                            Button("Entfernen") { change { $0.items.removeAll(where: \.isDone) } }.font(.caption)
                        }
                    }
                }
                if list.estimatedTotal > 0 || list.spentTotal > 0 {
                    Section("Kosten") {
                        LabeledContent("Geschätzt gesamt", value: Money.text(list.estimatedTotal))
                        LabeledContent("Im Wagen", value: Money.text(list.spentTotal))
                    }
                }
            }
            .themedForm().animation(theme.animation, value: list.items)
            .navigationTitle(list.name)
            .safeAreaInset(edge: .bottom) {
                HStack {
                    TextField("Artikel hinzufügen", text: $input, axis: .vertical).lineLimit(1...4).focused($isFocused).onSubmit(add).submitLabel(.done).accessibilityIdentifier("shoppingInput")
                    Button("Hinzufügen", systemImage: "plus.circle.fill", action: add).labelStyle(.iconOnly).font(.title2).disabled(input.isEmpty)
                }
                .padding(14).glassEffect(theme.glass.interactive(), in: .rect(cornerRadius: 24)).padding(.horizontal).padding(.bottom, 8)
            }
            .toolbar {
                ToolbarItem {
                    Menu("Mehr", systemImage: "ellipsis") {
                        Toggle("Nach Kategorien", systemImage: "square.grid.2x2", isOn: $groups)
                        Button("Alphabetisch sortieren", systemImage: "textformat") { change { $0.items.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } } }
                        Button("Alle wieder öffnen", systemImage: "arrow.counterclockwise") { change { l in for i in l.items.indices { l.items[i].isDone = false } } }
                        ShareLink("Als Text teilen", item: list.exportText)
                        Button("Als Vorlage duplizieren", systemImage: "plus.square.on.square") {
                            var copy = list
                            copy.id = UUID()
                            copy.name += " (Kopie)"
                            copy.createdAt = .now
                            copy.items = copy.items.map { var i = $0; i.id = UUID(); i.isDone = false; i.actualCents = nil; return i }
                            model.save(copy)
                        }
                    }
                }
                if !groups { ToolbarItem { EditButton() } }
            }
            .sheet(item: $editing) { item in ShoppingItemEditor(item: item) { new in change { l in if let i = l.items.firstIndex(where: { $0.id == new.id }) { l.items[i] = new } } } }
        } else { ContentUnavailableView("Liste nicht gefunden", systemImage: "cart") }
    }

    private func row(_ item: ShoppingItem) -> some View {
        HStack(spacing: 12) {
            Button { model.toggleShoppingItem(item.id) } label: { Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(.tint) }
                .buttonStyle(.plain).accessibilityLabel(item.isDone ? "\(item.name) zurücklegen" : "\(item.name) abhaken")
            Button { editing = item } label: {
                HStack {
                    VStack(alignment: .leading) {
                        Text(verbatim: item.name).strikethrough(item.isDone).foregroundStyle(item.isDone ? .secondary : .primary)
                        if !item.notes.isEmpty { Text(verbatim: item.notes).font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    Text(verbatim: item.quantityText).foregroundStyle(.secondary)
                    if let c = item.actualCents ?? item.estimatedCents { Text(verbatim: Money.text(c)).font(.footnote).foregroundStyle(.secondary) }
                }.contentShape(.rect)
            }.buttonStyle(.plain)
        }
        .swipeActions {
            Button("Löschen", systemImage: "trash", role: .destructive) { change { $0.items.removeAll { $0.id == item.id } } }
            Button("Duplizieren", systemImage: "plus.square.on.square") { change { l in var c = item; c.id = UUID(); c.isDone = false; l.items.append(c) } }.tint(.blue)
        }
    }

    private func add() {
        model.addShopping(ShoppingParser.parse(input), to: listID)
        input = ""
        isFocused = true
    }

    private func change(_ body: (inout ShoppingList) -> Void) {
        guard var list = model.shoppingLists.first(where: { $0.id == listID }) else { return }
        body(&list)
        model.save(list)
    }
}

struct ShoppingItemEditor: View {
    @State var item: ShoppingItem
    let onSave: (ShoppingItem) -> Void

    var body: some View {
        EditorFrame(title: "Artikel", canSave: !item.name.isEmpty, onSave: { onSave(item) }) {
            TextField("Name", text: $item.name)
            LabeledContent("Menge") { TextField("1", value: $item.quantity, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
            LabeledContent("Einheit") { TextField("z. B. kg", text: $item.unit).multilineTextAlignment(.trailing) }
            Picker("Kategorie", selection: $item.category) { ForEach(ShoppingCategory.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) } }
            price("Geschätzter Preis", $item.estimatedCents)
            price("Tatsächlicher Preis", $item.actualCents)
            TextField("Notiz", text: $item.notes, axis: .vertical)
        }
    }

    private func price(_ title: LocalizedStringKey, _ cents: Binding<Int?>) -> some View {
        LabeledContent(title) {
            TextField("–", value: Binding<Double?>(get: { cents.wrappedValue.map { Double($0) / 100 } }, set: { v in cents.wrappedValue = v.flatMap { $0 >= 0 && $0 < 1_000_000 ? Int(($0 * 100).rounded()) : nil } }),
                      format: .number.precision(.fractionLength(0...2))).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
            Text("€")
        }
    }
}

struct QuickShoppingView: View {
    let listID: UUID?
    @Environment(AppModel.self) private var model
    @State private var text = ""
    @State private var target: UUID?

    var body: some View {
        let items = ShoppingParser.parse(text)
        EditorFrame(title: "Einkauf hinzufügen", canSave: !items.isEmpty, onSave: { model.addShopping(items, to: target ?? listID) }) {
            Section { TextField("Milch, Brot, 2 Äpfel und 6 Eier", text: $text, axis: .vertical).lineLimit(2...6).accessibilityIdentifier("title") }
            let lists = model.shoppingLists.filter { !$0.isArchived }
            if lists.count > 1 { Picker("Liste", selection: $target) { ForEach(lists) { Text(verbatim: $0.name).tag(UUID?.some($0.id)) } }.onAppear { target = target ?? listID ?? lists.first?.id } }
            if !items.isEmpty { Section("Erkannte Artikel") { ForEach(items) { i in LabeledContent { Text(verbatim: i.quantityText) } label: { Label(i.name, systemImage: i.category.symbol) } } } }
        }
    }
}
