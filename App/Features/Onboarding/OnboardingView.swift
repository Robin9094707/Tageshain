import SwiftUI
import TageshainCore

struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var page = 0

    @State private var hasRisen = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch page {
                case 0: welcome
                case 1: personal
                default: style
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
            .simultaneousGesture(DragGesture(minimumDistance: 40).onEnded { drag in
                guard abs(drag.translation.width) > max(80, abs(drag.translation.height) * 2) else { return }
                withAnimation(theme.animation) { page = min(max(page + (drag.translation.width < 0 ? 1 : -1), 0), 2) }
            })
            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { i in Capsule().fill(page == 0 ? Color.white.opacity(i == 0 ? 1 : 0.45) : i == page ? theme.accent : theme.accent.opacity(0.25)).frame(width: i == page ? 22 : 8, height: 8) }
                }
                .accessibilityElement(children: .ignore).accessibilityLabel("Seite \(page + 1) von 3")
                Button { if page < 2 { withAnimation(theme.animation) { page += 1 } } else { finish() } } label: {
                    Text(page == 0 ? "Los geht’s" : page == 1 ? "Weiter" : "Fertig").fontWeight(.semibold).foregroundStyle(page == 0 ? theme.accent.mix(with: .black, by: 0.25) : .white).frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent).tint(page == 0 ? .white : theme.accent).controlSize(.extraLarge)
            }.padding()
        }
        .animation(theme.animation, value: page)
        .overlay(alignment: .topTrailing) {
            Button("Überspringen", action: finish).font(.subheadline.weight(.medium)).foregroundStyle(page == 0 ? Sky.text(7) : .primary).buttonStyle(.glass).padding(.horizontal).accessibilityIdentifier("skip")
                .environment(\.colorScheme, page == 0 ? .light : scheme)
        }
        .background {
            ZStack {
                ThemedBackground()
                if page == 0 {
                    Landscape(hour: 7, accent: theme.accent, hills: 0.5, rise: hasRisen ? 1 : 0, orbAt: UnitPoint(x: 0.8, y: 0.62), showsTrees: !typeSize.isAccessibilitySize)
                        .overlay {
                            // Ruhiger, dunkler Grund für die helle Schrift.
                            let ground = theme.accent.mix(with: .black, by: 0.45)
                            LinearGradient(stops: [.init(color: ground.opacity(0), location: 0.5), .init(color: ground.opacity(0.85), location: 0.7), .init(color: ground, location: 1)], startPoint: .top, endPoint: .bottom)
                        }
                        .ignoresSafeArea().transition(.opacity)
                }
            }
        }
        .onAppear { withAnimation(theme.animatesDecoration ? .easeOut(duration: 1.8) : nil) { hasRisen = true } }
    }

    private func finish() {
        model.updateSettings { $0.hasOnboarded = true }
        model.router.tab = Router.Tab(rawValue: model.settings.startTab) ?? .today
    }

    /// Sonnenaufgang über dem Hain; der Text erscheint, während die Sonne steigt.
    private var welcome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                TageshainLogo(color: theme.accent).frame(width: 76).padding(.bottom, 6)
                Text("Willkommen in\nTageshain").font(.system(.largeTitle, design: .rounded, weight: .bold))
                Text("Dein Alltag, in deinem Rhythmus.").font(.title3).opacity(0.75)
            }
            .foregroundStyle(Sky.text(7))
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 28).padding(.top, 56)
            .opacity(hasRisen ? 1 : 0).offset(y: hasRisen ? 0 : 18)
            // Bei sehr großer Schrift scrollen die Punkte mit, statt den Titel zu verdrängen.
            if typeSize.isAccessibilitySize { points.padding(20).background(theme.accent.mix(with: .black, by: 0.45), in: .rect(cornerRadius: 24)).padding() }
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            if !typeSize.isAccessibilitySize {
                points.padding(.horizontal, 28).padding(.bottom, 10).opacity(hasRisen ? 1 : 0).offset(y: hasRisen ? 0 : 30)
            }
        }
    }

    private var points: some View {
        VStack(alignment: .leading, spacing: 16) {
            point("lock.fill", "Bleibt auf deinem iPhone", "Kein Konto, keine Werbung, kein Tracking.")
            point("alarm.fill", "Alles an einem Ort", "Wecker, Aufgaben, Termine und Listen.")
            point("leaf.fill", "Ohne Druck", "Du nutzt nur, was dir guttut.")
        }
        .foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func point(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.body.weight(.semibold)).frame(width: 40, height: 40).background(.white.opacity(0.2), in: .circle).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) { Text(title).font(.headline); Text(text).font(.subheadline).opacity(0.9) }
        }.accessibilityElement(children: .combine)
    }

    private func intro(_ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 6) { Text(title).font(.system(.largeTitle, design: .rounded, weight: .bold)); Text(text).foregroundStyle(.secondary) }
                .padding(.top, 28).listRowBackground(Color.clear).listRowInsets(.init(top: 0, leading: 4, bottom: 0, trailing: 4))
        }
    }

    private var personal: some View {
        Form {
            intro("Erzähl mir von dir", "Alles ist freiwillig und lässt sich später ändern.")
            Section {
                TextField("Vorname oder Spitzname", text: model.binding(\.nickname))
                Picker("Bundesland", selection: model.binding(\.work.state)) { ForEach(FederalState.allCases) { Text(verbatim: $0.name).tag($0) } }
            }
            Section("Deine Arbeitstage") { WeekdayPicker(selection: model.binding(\.work.workWeekdays)) }
            Section { ModuleToggles() } header: { Text("Optionale Bereiche") }
        }.scrollContentBackground(.hidden).contentMargins(.bottom, 20)
    }

    private var style: some View {
        Form {
            intro("Mach es zu deinem", "Wähle Farben, die dir guttun.")
            Section("Erscheinungsbild") {
                Picker("Darstellung", selection: model.binding(\.appearance.scheme)) { ForEach(AppearanceSettings.Scheme.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }.pickerStyle(.segmented)
                ThemePicker()
            }
            Section { StartTabPicker() }
        }.scrollContentBackground(.hidden).contentMargins(.bottom, 20)
    }
}
