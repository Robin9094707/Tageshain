import CoreLocation
import SwiftUI
import TageshainCore

/// Erklärt den nötigen Standortzugriff und fragt ihn an der Stelle ab, an der er gebraucht wird.
struct LocationAccessRows: View {
    /// „Immer“ ist für die Funktion wirklich nötig, nicht nur möglich.
    var needsAlways = false
    @Environment(AppModel.self) private var model

    var body: some View {
        let service = model.location
        LabeledContent("Standort", value: PermissionText.location(service.status))
        switch service.status {
        case .authorizedAlways:
            Label("Tageshain kann deine Orte auch im Hintergrund prüfen.", systemImage: "checkmark.circle.fill").font(.footnote).foregroundStyle(.green)
        case .notDetermined:
            button("Standort erlauben") { await service.request(always: needsAlways) }
            if needsAlways { hint("iOS fragt in zwei Schritten: erst „Beim Verwenden“, danach „Immer“.") }
        case .authorizedWhenInUse:
            if service.canAskAlways {
                button("Zugriff „Immer“ erlauben") { await service.request(always: true) }
            } else {
                OpenSettingsButton()
                hint("iOS fragt nur einmal. Wähle in den Einstellungen unter „Standort“ jetzt „Immer“.")
            }
            hint(needsAlways ? "Zeitfenster, Wochentage und Mindestabstände prüft Tageshain im Hintergrund. Das geht nur mit „Immer“." : "Einfache Ortsregeln laufen schon so. „Immer“ brauchst du für Zeitfenster, Wochentage und Mindestabstände.")
        default:
            OpenSettingsButton()
            hint("Der Standort ist ausgeschaltet. Du kannst ihn in den iOS-Einstellungen wieder erlauben.")
        }
        if service.canMonitorInForegroundMode, !service.isPrecise {
            Label("Für Ortserinnerungen wird der genaue Standort benötigt.", systemImage: "scope").font(.footnote).foregroundStyle(.orange)
            if service.status == .authorizedAlways { OpenSettingsButton() }
        }
    }

    private func button(_ title: LocalizedStringKey, _ action: @escaping () async -> Void) -> some View {
        Button(title, systemImage: "location.fill") { Haptics.play(.tap); Task { await action() } }
    }
    private func hint(_ text: LocalizedStringKey) -> some View { Text(text).font(.footnote).foregroundStyle(.secondary) }
}
