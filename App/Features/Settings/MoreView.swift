import SwiftUI
import TageshainCore

struct MoreView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var router = model.router
        NavigationStack(path: $router.morePath) {
            List {
                if model.settings.simpleMode { SimpleMoreSections() } else {
                Section {
                    if model.settings.assistantEnabled { Button { router.sheet = .assistant } label: { Label("Hain-Assistent", systemImage: "wand.and.stars") } }
                    if model.settings.therapyEnabled { NavigationLink(value: MoreTarget.therapy) { Label("Therapie", systemImage: "person.2") } }
                    NavigationLink { VacationListView() } label: { Label("Urlaub & Auszeiten", systemImage: "beach.umbrella") }
                    NavigationLink { WorkCalendarView() } label: { Label("Arbeitstage & Schichten", systemImage: "briefcase") }
                    NavigationLink { PlacesView() } label: { Label("Orte", systemImage: "mappin.and.ellipse") }
                }
                Section("Für dich") { ForYouGrid().listRowInsets(EdgeInsets(top: 14, leading: 8, bottom: 14, trailing: 8)) }
                Section {
                    NavigationLink(value: MoreTarget.toolbox) {
                        HStack(spacing: 14) {
                            Image(systemName: "level.fill").font(.title3.weight(.semibold)).foregroundStyle(.white).frame(width: 48, height: 48).background(Color(hex: "#2F8F9D").gradient, in: .circle).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Werkzeugkasten").font(.headline)
                                Text("Wasserwaage, Zähler und mehr").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }.padding(.vertical, 4)
                    }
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
            }
            .navigationDestination(for: MoreTarget.self) { target in
                switch target {
                case .therapy: TherapyHomeView()
                case .commitments: CommitmentListView()
                case .countdowns: CountdownListView()
                case .studio: StudioView()
                case .departures: DepartureListView()
                case .lastTimes: LastTimeListView()
                case .things: ThingListView()
                case .toolbox: ToolboxView()
                case .level: LevelView()
                case .ruler: RulerView()
                case .counters: CounterListView()
                case .money: MoneyToolView()
                case .decision: DecisionView()
                }
            }
            .arrival(.more).themedForm().navigationTitle("Mehr").task { if model.tips.products.isEmpty { await model.tips.load() } }
        }
    }
}

/// Alle persönlichen Bereiche auf einen Blick.
private struct ForYouGrid: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6, alignment: .top), count: typeSize.isAccessibilitySize ? 1 : 3), spacing: 14) {
            tile("Dranbleiben", "checkmark.seal.fill", "#2F8F9D") { push(.commitments) }
            tile("Vorfreude", "gift.fill", "#7A5BB0") { push(.countdowns) }
            tile("Losgehen", "figure.walk", "#3B6FB5") { push(.departures) }
            tile("Zuletzt gemacht", "arrow.trianglehead.counterclockwise", "#3E7D5A") { push(.lastTimes) }
            tile("Wo liegt’s?", "shippingbox.fill", "#8A6A4F") { push(.things) }
            tile("Abendblick", "moon.haze.fill", "#6C63C7") { model.router.sheet = .evening }
            tile("Atempause", "wind", "#3A86B8") { model.router.sheet = .breathing }
            tile("Mein Hain", "tree.fill", "#3E7D5A") { model.router.sheet = .grove }
            tile("Widget-Werkstatt", "square.on.square.squareshape.controlhandles", "#C4506A") { push(.studio) }
        }
    }

    private func push(_ target: MoreTarget) { model.router.morePath.append(target) }

    private func tile(_ title: String, _ symbol: String, _ hex: String, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.play(.tap); action() } label: {
            VStack(spacing: 7) {
                Image(systemName: symbol).font(.title3.weight(.semibold)).foregroundStyle(.white).frame(width: 48, height: 48).background(Color(hex: hex).gradient, in: .circle).accessibilityHidden(true)
                Text(verbatim: title).font(.caption.weight(.medium)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
            }.frame(maxWidth: .infinity).contentShape(.rect)
        }.buttonStyle(.soft)
    }
}

struct ThemePicker: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12)], spacing: 12) {
            ForEach([.daytime] + AppearanceSettings.Theme.allCases.filter { $0 != .daytime }, id: \.self) { t in
                var a = model.settings.appearance
                let palette: Theme.Palette = { a.theme = t; return Theme.palette(for: a) }()
                let isOn = model.settings.appearance.theme == t
                Button { model.updateSettings { $0.appearance.theme = t } } label: {
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(LinearGradient(colors: t == .daytime ? [6.5, 9, 13, 18.5, 23].map { Sky.colors($0)[1] } : (t == .midnight ? palette.dark : palette.light).map { Color(hex: $0) }, startPoint: t == .daytime ? .leading : .topLeading, endPoint: t == .daytime ? .trailing : .bottomTrailing))
                            .frame(height: 58)
                            .overlay { if t == .daytime { Image(systemName: "sun.horizon.fill").font(.title3).foregroundStyle(.white).shadow(radius: 3) } else { Circle().fill(Color(hex: palette.accentHex)).frame(width: 24) } }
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
    @Environment(\.theme) private var theme
    var body: some View {
        let a = model.settings.appearance
        Form {
            Section("Design") { ThemePicker() }
            if a.theme == .daytime { DaytimeSection() }
            if a.theme == .custom {
                Section("Individuell") {
                    ColorField(title: "Akzentfarbe", hex: model.binding(\.appearance.accentHex))
                    ColorField(title: "Hintergrund (hell)", hex: model.binding(\.appearance.backgroundHex))
                }
            }
            Section {
                Picker("Darstellung", selection: model.binding(\.appearance.scheme)) { ForEach(AppearanceSettings.Scheme.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }.disabled(a.theme == .midnight)
                if a.scheme == .daytime, a.theme != .midnight {
                    TimeField(title: "Dunkel ab", time: model.binding(\.appearance.darkFrom))
                    TimeField(title: "Hell ab", time: model.binding(\.appearance.darkUntil))
                }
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
                if a.animations { Toggle("Begrüßung beim Start", isOn: model.binding(\.appearance.launchAnimation)) }
                if theme.animatesDecoration { NavigationLink("Begrüßungen ansehen") { SceneGallery() } }
            }
            Section { NavigationLink("Startseite anordnen") { DashboardSettings() } }
        }.themedForm().navigationTitle("Erscheinungsbild")
    }
}

/// Einstellungen und Vorschau für das Design „Tageszeit“. Der Regler färbt die ganze App sofort um.
private struct DaytimeSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        let hour = model.router.previewHour ?? Sky.hour(of: .now)
        Section {
            VStack(spacing: 12) {
                Landscape(hour: hour, accent: theme.accent(at: hour), hills: 0.3, travels: true).frame(height: 120).clipShape(.rect(cornerRadius: 18, style: .continuous))
                    .overlay(alignment: .topLeading) { Text(verbatim: TimeOfDay(minutes: Int((hour * 60).rounded())).text).font(.system(.title2, design: .rounded, weight: .bold)).monospacedDigit().foregroundStyle(Sky.text(hour)).padding(14) }
                Slider(value: Binding(get: { hour }, set: { new in
                    if Int(new) != Int(hour) { Haptics.play(.selection) }
                    model.router.previewHour = new
                }), in: 0...23.75) { Text("Vorschau der Uhrzeit") } minimumValueLabel: { Image(systemName: "moon.stars") } maximumValueLabel: { Image(systemName: "moon.stars.fill") }
                    .accessibilityValue(Text(verbatim: "\(TimeOfDay(minutes: Int((hour * 60).rounded())).text) Uhr"))
            }.padding(.vertical, 6)
            if model.router.previewHour != nil { Button("Zurück zu jetzt", systemImage: "clock.arrow.circlepath") { model.router.previewHour = nil; Haptics.play(.tap) } }
            LabeledContent("Stärke") { Slider(value: model.binding(\.appearance.daytimeStrength), in: 0.2...1) { Text("Stärke") }.frame(maxWidth: 200) }
            Toggle("Akzentfarbe wandert mit", isOn: model.binding(\.appearance.daytimeAccent))
        } header: { Text("Tageszeit") } footer: { Text("Morgens warm, tagsüber frisch, abends ruhig, nachts tiefblau. Jede Stunde gibt es in Hell und Dunkel. Der Regler zeigt nur eine Vorschau.") }
        .onDisappear { model.router.previewHour = nil }
    }
}

struct TherapyToggle: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Toggle("Therapieplanung", isOn: Binding(get: { model.settings.therapyEnabled }, set: { on in model.updateSettings {
            $0.therapyEnabled = on
            if on, !$0.dashboard.contains(.therapy) { $0.dashboard.append(.therapy) }
        } }))
    }
}

struct ModuleToggles: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        TherapyToggle()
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
            SimpleModeSection()
            Section("Persönlich (freiwillig)") {
                TextField("Vorname oder Spitzname", text: model.binding(\.nickname))
                OptionalDayField(title: "Geburtstag hinterlegen", day: model.binding(\.birthday))
                StartTabPicker()
            }
            Section { ModuleToggles() } header: { Text("Bereiche") } footer: { Text("Ausblenden löscht keine Daten.") }
            Section("Planung") {
                Stepper(model.settings.plannerBuffer == 0 ? "Kein Puffer zwischen Terminen" : "Puffer: \(model.settings.plannerBuffer) Min.", value: model.binding(\.plannerBuffer), in: 0...60, step: 5)
                TimeField(title: "Abendblick ab", time: model.binding(\.eveningFrom))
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
