import SwiftUI
import TageshainCore

struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var page = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack { Spacer(); Button("Überspringen", action: finish).accessibilityIdentifier("skip") }.padding()
            TabView(selection: $page) {
                welcome.tag(0)
                personal.tag(1)
                style.tag(2)
            }.tabViewStyle(.page(indexDisplayMode: .never))
            // Eigene Punkte: Die weißen Systempunkte sind auf hellem Hintergrund kaum zu sehen.
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { i in Capsule().fill(i == page ? theme.accent : theme.accent.opacity(0.25)).frame(width: i == page ? 22 : 8, height: 8) }
            }
            .animation(theme.animation, value: page).padding(.top, 8)
            .accessibilityElement(children: .ignore).accessibilityLabel("Seite \(page + 1) von 3")
            Button { if page < 2 { withAnimation(theme.animation) { page += 1 } } else { finish() } } label: { Text(page < 2 ? "Weiter" : "Los geht’s").frame(maxWidth: .infinity) }
                .buttonStyle(.glassProminent).controlSize(.extraLarge).padding()
        }.themedBackground()
    }

    private func finish() {
        model.updateSettings { $0.hasOnboarded = true }
        model.router.tab = Router.Tab(rawValue: model.settings.startTab) ?? .today
    }

    private var welcome: some View {
        ScrollView {
            VStack(spacing: 24) {
                TageshainLogo(color: theme.accent).frame(width: 130)
                Text("Willkommen in Tageshain – dein Alltag, in deinem Rhythmus.").font(.title.bold()).multilineTextAlignment(.center)
                VStack(alignment: .leading, spacing: 18) {
                    point("person.crop.circle.badge.xmark", "Ohne Registrierung", "Du brauchst kein Konto.")
                    point("iphone.gen3", "Auf deinem Gerät", "Deine persönlichen Daten bleiben standardmäßig hier.")
                    point("switch.2", "Du entscheidest", "Nutze nur die Funktionen, die du möchtest.")
                    point("paintpalette", "Ganz dein Stil", "Du kannst alles jederzeit anpassen.")
                }.card()
            }.padding().padding(.bottom, 40)
        }
    }

    private func point(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) { SymbolBadge(symbol: symbol, color: theme.accent); VStack(alignment: .leading) { Text(title).font(.headline); Text(text).font(.subheadline).foregroundStyle(.secondary) } }
    }

    private var personal: some View {
        Form {
            Section("Alles freiwillig") {
                TextField("Vorname oder Spitzname", text: model.binding(\.nickname))
                Picker("Bundesland", selection: model.binding(\.work.state)) { ForEach(FederalState.allCases) { Text(verbatim: $0.name).tag($0) } }
            }
            Section("Deine Arbeitstage") { WeekdayPicker(selection: model.binding(\.work.workWeekdays)) }
            Section { ModuleToggles() } header: { Text("Optionale Bereiche") }
        }.scrollContentBackground(.hidden).contentMargins(.bottom, 50)
    }

    private var style: some View {
        Form {
            Section("Erscheinungsbild") {
                Picker("Darstellung", selection: model.binding(\.appearance.scheme)) { ForEach(AppearanceSettings.Scheme.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }.pickerStyle(.segmented)
                ThemePicker()
            }
            Section { StartTabPicker() }
        }.scrollContentBackground(.hidden).contentMargins(.bottom, 50)
    }
}
