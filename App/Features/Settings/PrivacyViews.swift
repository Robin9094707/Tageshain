import CoreLocation
import EventKit
import StoreKit
import SwiftUI
import TageshainCore
import UniformTypeIdentifiers
import UserNotifications

enum PermissionText {
    static func notifications(_ s: UNAuthorizationStatus) -> String {
        switch s {
        case .authorized, .provisional, .ephemeral: "Erlaubt"
        case .denied: "Verweigert"
        default: "Noch nicht gefragt"
        }
    }
    static func location(_ s: CLAuthorizationStatus) -> String {
        switch s {
        case .authorizedAlways: "Immer"
        case .authorizedWhenInUse: "Beim Verwenden"
        case .denied, .restricted: "Verweigert"
        default: "Noch nicht gefragt"
        }
    }
    static func events(_ s: EKAuthorizationStatus) -> String {
        switch s {
        case .fullAccess: "Erlaubt"
        case .denied, .restricted: "Verweigert"
        case .writeOnly: "Nur hinzufügen"
        default: "Noch nicht gefragt"
        }
    }
}

struct PermissionsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let critical = Bundle.main.object(forInfoDictionaryKey: "TGCriticalAlertsApproved") as? Bool ?? false
        Form {
            Section {
                row("Wecker und Timer", "Lässt Wecker auch im Fokus klingeln.", model.alarmService.authorization == .authorized ? "Erlaubt" : model.alarmService.authorization == .denied ? "Verweigert" : "Noch nicht gefragt")
                row("Mitteilungen", "Für Erinnerungen, Termine und Routinen.", PermissionText.notifications(model.notifications.status))
                row("Zeitkritische Mitteilungen", "Dürfen Fokusmodi durchbrechen, wenn du das in iOS erlaubst.", model.notifications.timeSensitiveEnabled ? "Erlaubt" : "Nicht aktiv")
                row("Kritische Mitteilungen", "Benötigen eine Sondergenehmigung von Apple. Tageshain nutzt stattdessen echte Wecker und zeitkritische Mitteilungen.", critical ? "Genehmigt" : "Nicht verfügbar")
                row("Standort", "Für gespeicherte Orte und auf Wunsch für Messungen. „Immer“ ist nur für Ortsregeln mit Filtern nötig.", PermissionText.location(model.location.status))
                row("Apple Erinnerungen", "Nur zum Kopieren, nie zum Ändern.", PermissionText.events(EventKitService.status(.reminder)))
                row("Apple Kalender", "Nur zum Kopieren, nie zum Ändern.", PermissionText.events(EventKitService.status(.event)))
                row("\(PrivacyLock.biometryName)", "Schützt persönliche Bereiche.", PrivacyLock.isAvailable ? "Verfügbar" : "Kein Gerätecode eingerichtet")
                row("Live-Aktivitäten", "Zeigt laufende Timer, Routinen und Stunden auf dem Sperrbildschirm.", SessionActivityService.isAvailable ? "Erlaubt" : "Ausgeschaltet")
                row("Apple Intelligence", AssistantService.modelState.text, AssistantService.modelState == .available ? "Verfügbar" : "Nicht verfügbar")
                row("Siri und Kurzbefehle", "Therapieinhalte sind dort nie verfügbar.", model.settings.siriEnabled ? "Eingeschaltet" : "Ausgeschaltet")
            } footer: { Text("Tageshain fragt erst dann nach einer Erlaubnis, wenn du die passende Funktion nutzt.") }
            Section("Standort") { LocationAccessRows() }
            Section { OpenSettingsButton() }
        }
        .themedForm().navigationTitle("Berechtigungen")
        .task { await model.notifications.refreshStatus(); await model.alarmService.refreshAuthorization() }
    }

    private func row(_ title: String, _ text: String, _ status: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack { Text(verbatim: title); Spacer(); Text(verbatim: status).foregroundStyle(.secondary) }
            Text(verbatim: text).font(.footnote).foregroundStyle(.secondary)
        }.accessibilityElement(children: .combine)
    }
}

struct PrivacyView: View {
    @Environment(AppModel.self) private var model
    @State private var password = ""
    @State private var exportURL: URL?
    @State private var isWorking = false
    @State private var showsImporter = false
    @State private var pending: PendingImport?
    @State private var encrypted: Data?
    @State private var importPassword = ""
    @State private var confirmsDelete = false

    struct PendingImport: Identifiable { let id = UUID(); let items: [StoredItem]; let preview: BackupArchive.Preview }

    var body: some View {
        Form {
            Section("Schutz") {
                protected("App mit \(PrivacyLock.biometryName) schützen", \.locksApp)
                if model.settings.therapyEnabled {
                    protected("Therapie mit \(PrivacyLock.biometryName) schützen", \.locksTherapy)
                    Toggle("Diskreter Modus für Therapie", isOn: model.binding(\.discreetTherapy))
                }
                Toggle("Inhalt im App-Umschalter verbergen", isOn: model.binding(\.hidesInSwitcher))
            }
            Section {
                SecureField("Kennwort (empfohlen)", text: $password).textContentType(.newPassword)
                Button(isWorking ? "Wird erstellt …" : password.isEmpty ? "Unverschlüsselte Sicherung erstellen" : "Verschlüsselte Sicherung erstellen", systemImage: "square.and.arrow.up", action: export).disabled(isWorking || (!password.isEmpty && password.count < 8))
                if !password.isEmpty && password.count < 8 { Text("Mindestens 8 Zeichen").font(.footnote).foregroundStyle(.orange) }
                if let exportURL { ShareLink("Datei sichern oder teilen", item: exportURL) }
                Button("Kalender als ICS exportieren", systemImage: "calendar") { share("Tageshain-Kalender.ics", Data(ICSCalendar.export(model.events, now: .now).utf8)) }
                if !model.shoppingLists.isEmpty { Menu("Einkaufsliste als CSV") { ForEach(model.shoppingLists) { l in Button(l.name) { share("Einkaufsliste.csv", Data(("\u{FEFF}" + l.exportCSV).utf8)) } } } }
            } header: { Text("Sichern") } footer: { Text("Eine Sicherung enthält alle Daten, auch Therapienotizen. Ein vergessenes Kennwort lässt sich nicht wiederherstellen.") }
            Section { Button("Sicherung wiederherstellen …", systemImage: "square.and.arrow.down") { showsImporter = true } } header: { Text("Wiederherstellen") } footer: { Text("Vor dem Import siehst du genau, was sich ändert.") }
            Section { Toggle("In iCloud-/Computer-Backups einschließen", isOn: Binding(get: { model.settings.includesInBackup }, set: { on in model.updateSettings { $0.includesInBackup = on }; RecordStore.setExcludedFromBackup(!on) })) } footer: {
                Text("Ausgeschaltet verlassen deine Daten das Gerät auch nicht über Gerätebackups. Geht das iPhone verloren, sind sie ohne eigene Sicherung weg.")
            }
            Section("Transparenz") {
                Text("Tageshain hat keinen Server, keine Werbung und kein Tracking. Verbindungen entstehen nur durch Apple-Dienste: Beim Öffnen von „Mehr“ fragt iOS den App Store, ob die freiwillige Unterstützung verfügbar ist. Auch Siri kann eigene Verbindungen nutzen.").font(.footnote)
                if !model.store.unreadable.isEmpty { Label("\(model.store.unreadable.count) Einträge sind mit dieser Version nicht lesbar. Sie bleiben gespeichert und sind in jeder Sicherung enthalten.", systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
            }
            Section { Button("Alle Daten löschen", systemImage: "trash", role: .destructive) { confirmsDelete = true } }
        }
        .themedForm().navigationTitle("Datenschutz")
        .fileImporter(isPresented: $showsImporter, allowedContentTypes: [.json, .data]) { result in if case .success(let url) = result { open(url) } }
        .sheet(item: $pending) { ImportPreview(pending: $0) }
        .alert("Kennwort der Sicherung", isPresented: Binding(get: { encrypted != nil }, set: { if !$0 { encrypted = nil } })) {
            SecureField("Kennwort", text: $importPassword)
            Button("Öffnen") { decrypt() }
            Button("Abbrechen", role: .cancel) { importPassword = "" }
        }
        .confirmationDialog("Wirklich alle Daten löschen?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Unwiderruflich löschen", role: .destructive) { Task { await model.deleteAllData() } }
        } message: { Text("Alle Einträge, Wecker und Einstellungen werden entfernt. Das lässt sich nicht rückgängig machen.") }
    }

    private func protected(_ title: String, _ path: WritableKeyPath<AppSettings, Bool>) -> some View {
        Toggle(title, isOn: Binding(get: { model.settings[keyPath: path] }, set: { on in
            // Auch das Ausschalten verlangt eine Bestätigung.
            Task { if await model.lock.authenticate(reason: "Schutz ändern") { model.lock.isUnlocked = true; model.lock.isTherapyUnlocked = true; model.updateSettings { $0[keyPath: path] = on } } }
        })).disabled(!PrivacyLock.isAvailable)
    }

    private func share(_ name: String, _ data: Data) {
        do { exportURL = try BackupService.temporaryFile(name: name, data: data) } catch { model.alertMessage = "Die Datei konnte nicht erstellt werden." }
    }

    private func export() {
        isWorking = true
        let items = model.store.allItems(), secret = password
        let version = AboutView.version
        Task {
            defer { isWorking = false; password = "" }
            do {
                let data = try await Task.detached {
                    let plain = try BackupArchive.encode(items, appVersion: version, now: .now)
                    return secret.isEmpty ? plain : try BackupService.encrypt(plain, password: secret)
                }.value
                share("Tageshain-\(model.today).\(secret.isEmpty ? "json" : "tageshain")", data)
            } catch { model.alertMessage = "Die Sicherung konnte nicht erstellt werden." }
        }
    }

    private func open(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 100_000_000, let data = try? Data(contentsOf: url) else { model.alertMessage = "Die Datei konnte nicht gelesen werden."; return }
        if BackupService.isEncrypted(data) { encrypted = data } else { preview(data) }
    }

    private func decrypt() {
        guard let data = encrypted else { return }
        let secret = importPassword
        importPassword = ""
        Task {
            do { preview(try await Task.detached { try BackupService.decrypt(data, password: secret) }.value) } catch { model.alertMessage = "Das Kennwort stimmt nicht oder die Datei ist beschädigt." }
        }
    }

    private func preview(_ data: Data) {
        do {
            let items = try BackupArchive.decode(data)
            pending = PendingImport(items: items, preview: BackupArchive.preview(items, existing: model.store.allItems()))
        } catch { model.alertMessage = (error as? BackupArchive.Failure)?.message ?? "Die Sicherung ist nicht lesbar." }
    }
}

private struct ImportPreview: View {
    let pending: PrivacyView.PendingImport
    @Environment(AppModel.self) private var model
    @State private var replaces = false
    static let names = ["settings": "Einstellungen", "category": "Kategorien", "reminder": "Erinnerungen", "alarm": "Wecker", "timer": "Timer", "event": "Termine", "dayTemplate": "Planungsvorlagen", "routine": "Routinen", "routineLog": "Routine-Rückblick", "therapySession": "Therapietermine", "therapyTemplate": "Therapievorlagen", "moodEntry": "Stimmungseinträge", "shoppingList": "Einkaufslisten", "vacation": "Urlaub", "place": "Orte", "locationRule": "Ortsregeln", "alarmHistory": "Weckerverlauf", "countdown": "Vorfreude", "commitment": "Dranbleiben", "photo": "Bilder", "widgetDesign": "Widget-Entwürfe"]
    var body: some View {
        let p = pending.preview
        EditorFrame(title: "Wiederherstellen", canSave: p.newCount > 0 || (replaces && p.conflictCount > 0), onSave: {
            do { try model.replaceStoreContent(pending.items, replacingExisting: replaces) } catch { model.alertMessage = "Der Import ist fehlgeschlagen. Deine bisherigen Daten sind unverändert." }
        }) {
            Section("Neu") { if p.new.isEmpty { Text("Nichts Neues") }; ForEach(p.new.keys.sorted(), id: \.self) { LabeledContent(Self.names[$0] ?? "Andere", value: "\(p.new[$0] ?? 0)") } }
            if p.conflictCount > 0 {
                Section { ForEach(p.conflicting.keys.sorted(), id: \.self) { LabeledContent(Self.names[$0] ?? "Andere", value: "\(p.conflicting[$0] ?? 0)") }; Toggle("Durch Sicherung ersetzen", isOn: $replaces) } header: { Text("Auf diesem Gerät anders") } footer: { Text("Ausgeschaltet bleiben deine aktuellen Einträge erhalten.") }
            }
            if p.identical > 0 { LabeledContent("Bereits identisch", value: "\(p.identical)") }
        }
    }
}

struct SupportView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    var body: some View {
        let store = model.tips
        ScrollView {
            VStack(spacing: 18) {
                TageshainLogo(color: theme.accent).frame(width: 90)
                Text("Tageshain ist kostenlos und soll deinen Alltag erleichtern. Wenn dir die App gefällt, kannst du ihre Weiterentwicklung freiwillig unterstützen.").multilineTextAlignment(.center)
                if store.isLoading { ProgressView() } else if store.products.isEmpty { Text("Die Unterstützung ist zurzeit nicht verfügbar. Alle Funktionen stehen dir trotzdem vollständig offen.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).card() }
                ForEach(store.products) { p in
                    HStack {
                        Text(verbatim: p.displayName).font(.headline)
                        Spacer()
                        Button { Task { await store.purchase(p) } } label: { if store.purchasing == p.id { ProgressView() } else { Text(verbatim: p.displayPrice) } }.buttonStyle(.glassProminent).disabled(store.purchasing != nil)
                    }.card()
                }
                switch store.message {
                case .thanks: Label("Herzlichen Dank für deine Unterstützung!", systemImage: "heart.fill").foregroundStyle(.tint)
                case .pending: Text("Der Kauf wartet noch auf Bestätigung.")
                case .failed: Text("Der Kauf wurde nicht abgeschlossen.")
                case nil: EmptyView()
                }
                Text("Einmaliger Kauf, kein Abo. Es werden keine Funktionen freigeschaltet. Dies ist keine steuerlich absetzbare Spende.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }.padding()
        }.themedBackground().navigationTitle("Unterstützen").navigationBarTitleDisplayMode(.inline).task { await store.load() }
    }
}

struct AboutView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var taps = 0
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–" }
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "–" }

    var body: some View {
        List {
            VStack(spacing: 8) {
                Button {
                    guard model.settings.easterEggs else { return }
                    withAnimation(theme.animation) { taps += 1 }
                    Haptics.play(.selection)
                    if taps == 9 { model.updateSettings { $0.natureMode = true }; model.celebration += 1 }
                } label: { if taps >= 3 { GrowingTree(stage: taps - 2) } else { TageshainLogo(color: theme.accent).frame(width: 110) } }.buttonStyle(.plain)
                Text(verbatim: "Tageshain").font(.title.bold())
                Text("Dein Alltag. Dein Rhythmus. Dein Leben.").foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity).listRowBackground(Color.clear)
            Section { LabeledContent("Version", value: Self.version); LabeledContent("Build", value: Self.build) }
            Section("Gut zu wissen") {
                Text("Wecker mit Ausnahmen werden bis zu 60 Tage vorausgeplant. Öffne Tageshain gelegentlich, damit die Planung weiterläuft.")
                Text("Live-Aktivitäten können bei geschlossener App den nächsten Abschnitt nicht selbst umschalten. Countdown und Mitteilungen laufen weiter.")
                Text("Tageshain ersetzt keine medizinische Beratung oder Behandlung.")
            }.font(.subheadline)
        }.themedForm().navigationTitle("Über")
    }
}
