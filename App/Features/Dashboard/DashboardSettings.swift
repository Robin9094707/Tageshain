import SwiftUI
import TageshainCore

extension AppModel {
    func isCompact(_ card: DashboardCard) -> Bool { settings.compactCards.contains(card) }
    func setCompact(_ card: DashboardCard, _ on: Bool) {
        updateSettings { s in
            s.compactCards.removeAll { $0 == card }
            if on { s.compactCards.append(card) }
        }
        Haptics.play(.toggle)
    }
    func setColor(_ card: DashboardCard, _ hex: String?) { updateSettings { $0.cardColors[card.rawValue] = hex }; Haptics.play(.selection) }
    func hide(_ card: DashboardCard) { updateSettings { $0.dashboard.removeAll { $0 == card } }; Haptics.play(.tap) }
}

/// Farbauswahl für eine Karte, im Menü der Karte und in den Einstellungen.
struct CardColorMenu: View {
    let card: DashboardCard
    @Environment(AppModel.self) private var model
    static let colors: [(String, String)] = [("Grün", "#3E7D5A"), ("Türkis", "#2F8F9D"), ("Blau", "#3B6FB5"), ("Violett", "#7A5BB0"), ("Rosa", "#C4506A"), ("Orange", "#C07A2C"), ("Grau", "#5A6B7B")]

    var body: some View {
        let current = model.settings.cardColors[card.rawValue]
        Menu("Farbe", systemImage: "paintpalette") {
            Button { model.setColor(card, nil) } label: { Label("Wie das Design", systemImage: current == nil ? "checkmark" : "circle.dashed") }
            ForEach(Self.colors, id: \.1) { name, hex in
                Button { model.setColor(card, hex) } label: {
                    Label { Text(verbatim: name) } icon: { Image(systemName: current == hex ? "checkmark.circle.fill" : "circle.fill").symbolRenderingMode(.palette).foregroundStyle(Color(hex: hex)) }
                }.tint(Color(hex: hex))
            }
        }
    }
}

struct DashboardSettings: View {
    @Environment(AppModel.self) private var model
    @State private var headerDraft: StoredPhoto?
    @State private var confirmsReset = false

    var body: some View {
        let s = model.settings
        List {
            Section("Kopfbereich") {
                Picker("Stil", selection: model.binding(\.header)) { ForEach(AppSettings.HeaderStyle.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }
                if s.header == .photo {
                    PhotoField(photoID: Binding(get: { s.headerPhotoID }, set: { if $0 == nil { model.setHeaderPhoto(nil) } }), crop: Binding(get: { model.settings.headerCrop }, set: { new in model.updateSettings { $0.headerCrop = new } }), draft: $headerDraft,
                               frames: [CropFrame(title: "Startseite", size: CGSize(width: 362, height: 206), face: AnyView(DashboardHeader.shade.overlay(alignment: .topLeading) { Text(verbatim: model.greeting(at: .now)).font(.title.bold()).foregroundStyle(.white).padding(18) }))])
                        .buttonStyle(.borderless)
                }
                if s.header == .landscape || s.header == .photo, !s.dashboard.contains(.timeline) { Toggle("Als Nächstes anzeigen", isOn: model.binding(\.headerShowsNext)) }
            }
            Section {
                ForEach(s.dashboard) { card in
                    HStack(spacing: 14) {
                        SymbolBadge(symbol: card.symbol, color: s.cardColors[card.rawValue].map { Color(hex: $0) } ?? .accentColor)
                        Text(verbatim: card.title)
                        Spacer(minLength: 0)
                        if card != .quickActions {
                            Button(model.isCompact(card) ? "Halbe Breite" : "Ganze Breite", systemImage: model.isCompact(card) ? "rectangle.split.2x1.fill" : "rectangle.fill") { model.setCompact(card, !model.isCompact(card)) }
                                .labelStyle(.iconOnly).buttonStyle(.borderless).contentTransition(.symbolEffect(.replace))
                                .accessibilityLabel("Breite von \(card.title)").accessibilityValue(model.isCompact(card) ? "Halb" : "Ganz")
                        }
                        CardColorMenu(card: card).labelStyle(.iconOnly).buttonStyle(.borderless).accessibilityLabel("Farbe von \(card.title)")
                        Button("Ausblenden", systemImage: "minus.circle.fill") { model.hide(card) }
                            .labelStyle(.iconOnly).foregroundStyle(.red).buttonStyle(.borderless).accessibilityLabel("\(card.title) ausblenden")
                    }
                }
                .onMove { from, to in model.updateSettings { $0.dashboard.move(fromOffsets: from, toOffset: to) } }
            } header: { Text("Karten") } footer: { Text("Zwei halbe Karten hintereinander stehen nebeneinander. Auf der Startseite geht es auch direkt: Halte eine Karte gedrückt.") }
            let hidden = DashboardCard.allCases.filter { !s.dashboard.contains($0) && ($0 != .therapy || s.therapyEnabled) }
            if !hidden.isEmpty {
                Section("Weitere Karten") {
                    ForEach(hidden) { card in
                        row(card.title, card.symbol) { model.updateSettings { $0.dashboard.append(card) } }
                    }
                }
            }
            Section("Schnellaktionen") {
                ForEach(shownActions) { action in
                    HStack {
                        Label(action.title, systemImage: action.symbol)
                        Spacer()
                        Button("Ausblenden", systemImage: "minus.circle.fill") { model.updateSettings { $0.quickActions.removeAll { $0 == action } } }
                            .labelStyle(.iconOnly).foregroundStyle(.red).buttonStyle(.borderless).accessibilityLabel("\(action.title) ausblenden")
                    }
                }
                .onMove { from, to in
                    var list = shownActions
                    list.move(fromOffsets: from, toOffset: to)
                    // Gerade nicht verfügbare Aktionen behalten ihren Platz am Ende.
                    model.updateSettings { s in s.quickActions = list + s.quickActions.filter { !list.contains($0) } }
                }
                ForEach(QuickAction.allCases.filter { !s.quickActions.contains($0) && model.isAvailable($0) }) { action in
                    row(action.title, action.symbol) { model.updateSettings { $0.quickActions.append(action) } }
                }
            }
            Section { Button("Anordnung zurücksetzen", systemImage: "arrow.counterclockwise") { confirmsReset = true }.buttonStyle(.borderless) }
        }
        .environment(\.editMode, .constant(.active))
        .onChange(of: headerDraft) { _, photo in if let photo { model.setHeaderPhoto(photo) } }
        .confirmationDialog("Startseite zurücksetzen?", isPresented: $confirmsReset, titleVisibility: .visible) {
            Button("Zurücksetzen", role: .destructive) {
                model.setHeaderPhoto(nil)
                model.updateSettings { s in
                    s.dashboard = AppSettings.standardDashboard + (s.therapyEnabled ? [.therapy] : [])
                    s.compactCards = AppSettings.standardCompact
                    s.cardColors = [:]
                    s.quickActions = QuickAction.standard
                    s.header = .landscape
                    s.headerShowsNext = true
                }
            }
        } message: { Text("Nur Anordnung, Farben und Kopfbild. Deine Inhalte bleiben erhalten.") }
        .themedForm().navigationTitle("Startseite").navigationBarTitleDisplayMode(.inline)
    }

    private var shownActions: [QuickAction] { model.settings.quickActions.filter(model.isAvailable) }

    private func row(_ title: String, _ symbol: String, add: @escaping () -> Void) -> some View {
        HStack {
            Label(title, systemImage: symbol)
            Spacer()
            Button("Hinzufügen", systemImage: "plus.circle.fill") { add(); Haptics.play(.added) }
                .labelStyle(.iconOnly).foregroundStyle(.green).buttonStyle(.borderless).accessibilityLabel("\(title) hinzufügen")
        }
    }
}
