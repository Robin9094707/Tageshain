import SwiftUI
import TageshainCore
import UIKit

/// Haptik passend zur Aktion. Standard sind die Systemmuster von iOS; Stärke und Gruppen sind einstellbar.
@MainActor
enum Haptics {
    enum Kind {
        /// Etwas wurde erledigt oder bestätigt.
        case success
        /// Etwas Neues wurde angelegt.
        case added
        /// Raster beim Schieben, Blättern und Auswählen.
        case selection
        case tap, toggle, warning, breath
        /// Zunehmender Druck beim Gedrückthalten, 0 bis 1.
        case hold(Double)

        var group: AppearanceSettings.HapticGroup {
            switch self {
            case .success, .added: .success
            case .selection: .slide
            case .tap, .toggle, .hold: .tap
            case .warning: .warning
            case .breath: .breathing
            }
        }
    }

    static var appearance = AppearanceSettings()

    static func play(_ kind: Kind) {
        guard appearance.haptics, !appearance.mutedHaptics.contains(kind.group.rawValue) else { return }
        let strength = appearance.hapticStrength
        let level: Double = switch strength { case .soft: 0.45; case .normal: 0.8; case .strong: 1 }
        switch kind {
        case .success:
            if strength == .soft { impact(.soft, 0.4); later(0.11) { impact(.soft, 0.65) } } else {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                if strength == .strong { impact(.heavy, 1) }
            }
        case .added:
            impact(.soft, level * 0.8)
            later(0.09) { impact(strength == .soft ? .light : .rigid, level) }
        case .selection:
            switch strength {
            case .soft: impact(.soft, 0.35)
            case .normal: UISelectionFeedbackGenerator().selectionChanged()
            case .strong: impact(.rigid, 0.75)
            }
        case .tap: impact(.light, level)
        case .toggle: impact(strength == .strong ? .heavy : .medium, level)
        case .warning: if strength == .soft { impact(.light, 0.6) } else { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
        case .breath: impact(.soft, level)
        case .hold(let progress): impact(.soft, level * (0.3 + 0.7 * min(max(progress, 0), 1)))
        }
    }

    private static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle, _ intensity: Double) { UIImpactFeedbackGenerator(style: style).impactOccurred(intensity: intensity) }

    private static func later(_ seconds: Double, _ work: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            work()
        }
    }
}

struct HapticSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let a = model.settings.appearance
        Form {
            Section {
                Toggle("Haptik", isOn: Binding(get: { a.haptics }, set: { on in model.updateSettings { $0.appearance.haptics = on }; Haptics.play(.toggle) }))
                if a.haptics {
                    Picker("Stärke", selection: Binding(get: { a.hapticStrength }, set: { value in model.updateSettings { $0.appearance.hapticStrength = value }; Haptics.play(.success) })) {
                        ForEach(AppearanceSettings.HapticStrength.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) }
                    }.pickerStyle(.segmented)
                }
            } footer: { Text("„Standard“ nutzt die Muster von iOS. Ist die Systemhaptik in den iOS-Einstellungen aus, bleibt auch Tageshain still.") }
            if a.haptics {
                Section {
                    ForEach(AppearanceSettings.HapticGroup.allCases) { group in
                        Toggle(group.title, isOn: Binding(get: { !a.mutedHaptics.contains(group.rawValue) }, set: { on in
                            model.updateSettings { if on { $0.appearance.mutedHaptics.remove(group.rawValue) } else { $0.appearance.mutedHaptics.insert(group.rawValue) } }
                            if on { Haptics.play(sample(group)) }
                        }))
                    }
                } header: { Text("Wann soll es sich melden?") } footer: { Text("Beim Einschalten spürst du sofort eine Probe.") }
            }
        }.themedForm().navigationTitle("Haptik").navigationBarTitleDisplayMode(.inline)
    }

    private func sample(_ group: AppearanceSettings.HapticGroup) -> Haptics.Kind {
        switch group { case .tap: .toggle; case .slide: .selection; case .success: .success; case .warning: .warning; case .breathing: .breath }
    }
}
