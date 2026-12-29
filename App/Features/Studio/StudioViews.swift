import SwiftUI
import TageshainCore

/// Verkleinerte Vorschau in den echten Maßen eines Widgets.
struct ScaledPreview: View {
    let design: WidgetDesign
    let snapshot: SharedSnapshot
    let photo: UIImage?
    var size: WidgetSize = .small
    var scale = 1.0
    var body: some View {
        DesignPreview(design: design, snapshot: snapshot, photo: photo, size: size)
            .scaleEffect(scale).frame(width: size.points.width * scale, height: size.points.height * scale)
    }
}

/// Werkstatt für selbst gestaltete Widgets.
struct StudioView: View {
    @Environment(AppModel.self) private var model
    @State private var snapshot = SharedSnapshot()

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 16)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if !model.settings.widgetsShowTitles {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Titel und Bilder sind in Widgets ausgeblendet", systemImage: "eye.slash").font(.headline)
                        Text("Deine Widgets zeigen deshalb nur neutrale Angaben und keine eigenen Bilder.").font(.subheadline).foregroundStyle(.secondary)
                        Button("In Widgets zeigen") { model.updateSettings { $0.widgetsShowTitles = true }; Haptics.play(.toggle) }.buttonStyle(.glass)
                    }.card()
                }
                if !model.designs.isEmpty {
                    grid("Deine Entwürfe", model.designs) { model.router.sheet = .design($0) }
                }
                grid("Vorlagen", WidgetDesign.templates) { template in
                    var d = template
                    d.id = UUID()
                    model.router.sheet = .design(d)
                }
                VStack(alignment: .leading, spacing: 12) {
                    CardHeader(title: "So kommt es auf den Home-Bildschirm", symbol: "iphone")
                    ForEach(Array(["Halte eine freie Stelle auf dem Home-Bildschirm gedrückt.", "Tippe auf „Bearbeiten“ und dann auf „Widget hinzufügen“.", "Wähle Tageshain und das Widget „Mein Widget“.", "Halte das Widget gedrückt, tippe auf „Widget bearbeiten“ und wähle deinen Entwurf."].enumerated()), id: \.offset) { i, text in
                        Label { Text(verbatim: text).font(.subheadline) } icon: { Image(systemName: "\(i + 1).circle.fill").foregroundStyle(.tint) }
                    }
                }.card()
            }.padding().padding(.bottom, 80)
        }
        .overlay(alignment: .bottomTrailing) { FloatingAddButton(label: "Widget gestalten") { model.router.sheet = .design(WidgetDesign()) } }
        .themedBackground().navigationTitle("Widget-Werkstatt").navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: refresh)
        .onChange(of: model.router.sheet == nil) { refresh() }
    }

    private func refresh() { snapshot = model.makeSnapshot(showTitles: true) }

    private func grid(_ title: LocalizedStringKey, _ designs: [WidgetDesign], action: @escaping (WidgetDesign) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title3.bold())
            LazyVGrid(columns: columns, spacing: 18) {
                ForEach(designs) { d in
                    Button { Haptics.play(.tap); action(d) } label: {
                        VStack(spacing: 8) {
                            ScaledPreview(design: d, snapshot: snapshot, photo: model.photo(d.photoID), scale: 0.9).shadow(color: .black.opacity(0.14), radius: 10, y: 5)
                            Text(verbatim: d.name).font(.subheadline.weight(.medium)).lineLimit(1)
                        }
                    }.buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel("Entwurf \(d.name)").accessibilityAddTraits(.isButton)
                }
            }
        }
    }
}

struct DesignEditor: View {
    @State var design: WidgetDesign
    @State private var draft: StoredPhoto?
    @State private var size: WidgetSize = .small
    @State private var snapshot = SharedSnapshot()
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    private var exists: Bool { model.designs.contains { $0.id == design.id } }

    var body: some View {
        EditorFrame(title: "Widget gestalten", canSave: !design.name.trimmingCharacters(in: .whitespaces).isEmpty, onSave: {
            model.save(design, photo: draft)
            model.router.toast = Toast(symbol: "square.on.square", title: design.name, text: "Auf dem Home-Bildschirm als „Mein Widget“ wählbar", colorHex: design.colorHex)
        }) {
            Section {
                VStack(spacing: 14) {
                    ScaledPreview(design: design, snapshot: snapshot, photo: model.photo(design.photoID), size: size, scale: size == .small ? 1 : size == .medium ? 0.88 : 0.66)
                        .shadow(color: .black.opacity(0.18), radius: 14, y: 8).frame(maxWidth: .infinity).frame(height: size == .large ? 262 : 180)
                    Picker("Größe", selection: $size) { ForEach(WidgetSize.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }.pickerStyle(.segmented)
                }.listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            }
            .animation(theme.animation, value: size).animation(theme.animation, value: design)
            Section("Inhalt") {
                TextField("Name", text: $design.name).accessibilityIdentifier("title")
                Picker("Zeigt", selection: $design.content) { ForEach(WidgetDesign.Content.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }
                if design.content == .countdown {
                    Picker("Countdown", selection: $design.countdownID) {
                        Text("Immer der nächste").tag(UUID?.none)
                        ForEach(model.upcomingCountdowns, id: \.item.id) { Text(verbatim: $0.item.title).tag(UUID?.some($0.item.id)) }
                    }
                }
                if design.content == .text { TextField("Dein Text", text: $design.text, axis: .vertical).lineLimit(2...5) }
            }
            Section("Hintergrund") {
                Picker("Art", selection: $design.background) { ForEach(WidgetDesign.Background.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }
                if design.background == .photo {
                    PhotoField(photoID: $design.photoID, focus: $design.photoFocus, draft: $draft)
                    LabeledContent("Abdunkeln") { Slider(value: $design.dim, in: 0...0.8) { Text("Abdunkeln") }.frame(maxWidth: 200) }
                }
                if design.background != .photo { ColorField(title: design.background == .gradient ? "Erste Farbe" : "Farbe", hex: $design.colorHex) }
                if design.background == .gradient { ColorField(title: "Zweite Farbe", hex: $design.secondHex) }
            }
            if design.content != .photo {
                Section("Schrift") {
                    Picker("Schriftart", selection: $design.lettering) { ForEach(WidgetDesign.Lettering.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }
                    Picker("Position", selection: $design.position) { ForEach(WidgetDesign.Position.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }.pickerStyle(.segmented)
                    if design.background == .photo || design.background == .gradient { Toggle("Helle Schrift", isOn: $design.usesLightText) }
                    Toggle("Symbol zeigen", isOn: $design.showsSymbol)
                }
            }
            if exists { Section { Button("Entwurf löschen", systemImage: "trash", role: .destructive) { model.remove(design); dismiss() } } }
        }
        .onAppear { snapshot = model.makeSnapshot(showTitles: true) }
        .onChange(of: design.content) { Haptics.play(.selection) }
        .onChange(of: design.background) { Haptics.play(.selection) }
        .onChange(of: size) { Haptics.play(.selection) }
    }
}
