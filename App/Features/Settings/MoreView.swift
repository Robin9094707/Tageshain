import SwiftUI
import TageshainCore

struct MoreView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var router = model.router
        NavigationStack(path: $router.morePath) {
            List {
                Section {
                    if model.settings.assistantEnabled { Button { router.sheet = .assistant } label: { Label("Hain-Assistent", systemImage: "wand.and.stars") } }
                    if model.settings.therapyEnabled { NavigationLink(value: MoreTarget.therapy) { Label("Therapie", systemImage: "person.2") } }
                    NavigationLink { VacationListView() } label: { Label("Urlaub & Auszeiten", systemImage: "beach.umbrella") }
                    NavigationLink { WorkCalendarView() } label: { Label("Arbeitstage & Schichten", systemImage: "briefcase") }
                    NavigationLink { PlacesView() } label: { Label("Orte", systemImage: "mappin.and.ellipse") }
                }
                Section("Für dich") {
                    NavigationLink(value: MoreTarget.commitments) { Label("Dranbleiben", systemImage: "checkmark.seal") }
                    NavigationLink(value: MoreTarget.countdowns) { Label("Vorfreude", systemImage: "gift") }
                    NavigationLink(value: MoreTarget.studio) { Label("Widget-Werkstatt", systemImage: "square.on.square.squareshape.controlhandles") }
                    Button { router.sheet = .breathing } label: { Label { Text("Atempause").foregroundStyle(Color.primary) } icon: { Image(systemName: "wind") } }
                    Button { router.sheet = .grove } label: { Label { Text("Mein Hain").foregroundStyle(Color.primary) } icon: { Image(systemName: "tree") } }
                }
                Section("Einstellungen") {
                    NavigationLink { AppearanceView() } label: { Label("Erscheinungsbild", systemImage: "paintpalette") }
                    NavigationLink { GeneralSettingsView() } label: { Label("Allgemein & Bereiche", systemImage: "square.grid.2x2") }
                    NavigationLink { CategoriesView() } label: { Label("Kategorien", systemImage: "tag") }
                    NavigationLink { NotificationSettingsView() } label: { Label("Mitteilungen", systemImage: "bell.badge") }
                    NavigationLink { PermissionsView() } label: { Label("Berechtigungen", systemImage: "hand.raised") }
                    NavigationLink { PrivacyView() } label: { Label("Datenschutz & Sicherung", systemImage: "lock.shield") }
                }
                Section {
                    // Erst sichtbar, wenn die Produkte in App Store Connect eingerichtet sind.
                    if !model.tips.products.isEmpty { NavigationLink { SupportView() } label: { Label("Tageshain unterstützen", systemImage: "heart") } }
                    NavigationLink { AboutView() } label: { Label("Über Tageshain", systemImage: "info.circle") }
                }
            }
            .navigationDestination(for: MoreTarget.self) { target in
                switch target {
                case .therapy: TherapyHomeView()
                case .commitments: CommitmentListView()
                case .countdowns: CountdownListView()
                case .studio: StudioView()
                }
            }
            .themedForm().navigationTitle("Mehr").task { if model.tips.products.isEmpty { await model.tips.load() } }
        }
    }
}

struct ThemePicker: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12)], spacing: 12) {
            ForEach(AppearanceSettings.Theme.allCases, id: \.self) { t in
                var a = model.settings.appearance
                let palette: Theme.Palette = { a.theme = t; return Theme.palette(for: a) }()
                let isOn = model.settings.appearance.theme == t
                Button { model.updateSettings { $0.appearance.theme = t } } label: {
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(LinearGradient(colors: (t == .midnight ? palette.dark : palette.light).map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(height: 58)
                            .overlay { Circle().fill(Color(hex: palette.accentHex)).frame(width: 24) }
                            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary), lineWidth: isOn ? 3 : 1) }
                        Text(verbatim: t.title).font(.caption).multilineTextAlignment(.center).lineLimit(2, reservesSpace: true)
                    }
                }.buttonStyle(.plain).accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }.padding(.vertical, 6)
    }
}

struct AppearanceView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let a = model.settings.appearance
        Form {
            Section("Design") { ThemePicker() }
            if a.theme == .custom {
                Section("Individuell") {
                    ColorField(title: "Akzentfarbe", hex: model.binding(\.appearance.accentHex))
                    ColorField(title: "Hintergrund (hell)", hex: model.binding(\.appearance.backgroundHex))
                }
            }
            Section {
                Picker("Darstellung", selection: model.binding(\.appearance.scheme)) { ForEach(AppearanceSettings.Scheme.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }.disabled(a.theme == .midnight)
                Toggle("Farbverlauf im Hintergrund", isOn: model.binding(\.appearance.usesGradient))
                Picker("Liquid Glass", selection: model.binding(\.appearance.glass)) { ForEach(AppearanceSettings.Glass.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }
                Picker("Layout", selection: model.binding(\.appearance.density)) { ForEach(AppearanceSettings.Density.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }
            } footer: { Text("Die Glasart gilt für Bedienelemente von Tageshain. Navigations- und Tableisten steuert iOS. „Transparenz reduzieren“ und „Bewegung reduzieren“ werden immer beachtet.") }
            Section("Karten") {
                Toggle("Karten einfärben", isOn: Binding(get: { !a.cardHex.isEmpty }, set: { on in model.updateSettings { $0.appearance.cardHex = on ? "#3E7D5A" : "" } }))
                if !a.cardHex.isEmpty { ColorField(title: "Kartenfarbe", hex: model.binding(\.appearance.cardHex)) }
            }
            Section("Gefühl") {
                NavigationLink { HapticSettingsView() } label: { LabeledContent("Haptik", value: a.haptics ? a.hapticStrength.title : "Aus") }
                Toggle("Animationen", isOn: model.binding(\.appearance.animations))
            }
            Section { NavigationLink("Startseite anordnen") { DashboardSettings() } }
        }.themedForm().navigationTitle("Erscheinungsbild")
    }
}

struct ModuleToggles: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Toggle("Therapieplanung", isOn: Binding(get: { model.settings.therapyEnabled }, set: { on in model.updateSettings {
            $0.therapyEnabled = on
            if on, !$0.dashboard.contains(.therapy) { $0.dashboard.append(.therapy) }
        } }))
        if model.settings.therapyEnabled { Toggle("Stimmungstagebuch", isOn: model.binding(\.moodEnabled)) }
        Toggle("Haushalt & Müllabfuhr", isOn: model.binding(\.householdEnabled))
        Toggle("Hain-Assistent", isOn: model.binding(\.assistantEnabled))
    }
}

struct StartTabPicker: View {
    @Environment(AppModel.self) private var model
    var body: some View { Picker("App öffnet mit", selection: model.binding(\.startTab)) { ForEach(Router.Tab.allCases, id: \.self) { Text(verbatim: $0.title).tag($0.rawValue) } } }
}

struct GeneralSettingsView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Form {
            Section("Persönlich (freiwillig)") {
                TextField("Vorname oder Spitzname", text: model.binding(\.nickname))
                OptionalDayField(title: "Geburtstag hinterlegen", day: model.binding(\.birthday))
                StartTabPicker()
            }
            Section { ModuleToggles() } header: { Text("Bereiche") } footer: { Text("Ausblenden löscht keine Daten.") }
            Section("Planung") {
                Stepper(model.settings.plannerBuffer == 0 ? "Kein Puffer zwischen Terminen" : "Puffer: \(model.settings.plannerBuffer) Min.", value: model.binding(\.plannerBuffer), in: 0...60, step: 5)
                Stepper("Schlummern: \(model.settings.snoozeMinutes) Min.", value: model.binding(\.snoozeMinutes), in: 5...180, step: 5)
            }
            Section("Verlauf") {
                Toggle("Temporäre Wecker im Verlauf behalten", isOn: model.binding(\.keepsAlarmHistory))
                Toggle("Timer-Verlauf", isOn: model.binding(\.keepsTimerHistory))
            }
            Section("Systemintegration") {
                Toggle("Siri und Kurzbefehle", isOn: model.binding(\.siriEnabled))
                Toggle("Spotlight-Suche", isOn: model.binding(\.spotlightEnabled))
                Toggle("Titel in Widgets anzeigen", isOn: model.binding(\.widgetsShowTitles))
            }
            Section { Toggle("Kleine Überraschungen", isOn: model.binding(\.easterEggs)); if model.settings.easterEggs, model.settings.natureMode { Label("Naturmodus entdeckt", systemImage: "leaf") } }
        }.themedForm().navigationTitle("Allgemein")
    }
}

struct CategoriesView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: ItemCategory?
    var body: some View {
        List {
            ForEach(model.categories) { c in Button { editing = c } label: { HStack { SymbolBadge(symbol: c.symbol, color: Color(hex: c.colorHex)); Text(verbatim: c.name) } }.buttonStyle(.plain) }
                .onDelete { o in model.delete(o.map { model.categories[$0] }) }
            Button("Kategorie hinzufügen", systemImage: "plus") { var c = ItemCategory(); c.order = (model.categories.map(\.order).max() ?? 0) + 1; editing = c }
        }
        .themedForm().navigationTitle("Kategorien")
        .sheet(item: $editing) { CategoryEditor(category: $0) }
    }
}

private struct CategoryEditor: View {
    @State var category: ItemCategory
    @Environment(AppModel.self) private var model
    var body: some View {
        EditorFrame(title: "Kategorie", canSave: !category.name.isEmpty, onSave: { model.save(category) }) {
            TextField("Name", text: $category.name)
            SymbolField(symbol: $category.symbol)
            ColorField(title: "Farbe", hex: $category.colorHex)
        }
    }
}

struct NotificationSettingsView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Form {
            Section {
                LabeledContent("Status", value: PermissionText.notifications(model.notifications.status))
                LabeledContent("Aktuell geplant", value: "\(model.notifications.pendingCount) von \(NotificationPlanner.systemLimit)")
                if let until = model.notifications.plannedUntil { LabeledContent("Geplant bis") { Text(until, format: .dateTime.day().month().hour().minute()) } }
                if model.notifications.status == .notDetermined { Button("Mitteilungen erlauben") { Task { await model.notifications.requestAuthorization(); await model.syncNow() } } }
                if model.notifications.status == .denied { OpenSettingsButton() }
            } footer: { Text("iOS hält höchstens 64 Mitteilungen vor. Tageshain plant die nächsten zuerst und füllt beim Öffnen nach.") }
            Section {
                Picker("Beim Antippen", selection: model.binding(\.notificationOpensPreview)) {
                    Text("Vorschau zeigen").tag(true)
                    Text("Direkt öffnen").tag(false)
                }
            } footer: { Text("Die Vorschau zeigt den Eintrag mit passenden Knöpfen. „Direkt öffnen“ springt sofort zum Eintrag.") }
            Section { TimeField(title: "Uhrzeit für ganztägige Aufgaben", time: model.binding(\.allDayTime)); Toggle("Anzahl am App-Symbol", isOn: model.binding(\.showsBadge)) }
            ForEach(NotificationKind.allCases.filter { model.settings.therapyEnabled || ($0 != .therapy && $0 != .therapySegment) }) { kind in
                Section(kind.title) {
                    let p = Binding(get: { model.settings.notificationPreferences[kind.rawValue] ?? NotificationPreference() }, set: { v in model.updateSettings { $0.notificationPreferences[kind.rawValue] = v } })
                    Toggle("Aktiv", isOn: p.isEnabled)
                    if p.wrappedValue.isEnabled {
                        if kind != .therapySegment { Toggle("Ton", isOn: p.playsSound) }
                        Toggle("Zeitkritisch", isOn: p.isTimeSensitive)
                    }
                }
            }
        }.themedForm().navigationTitle("Mitteilungen")
    }
}
