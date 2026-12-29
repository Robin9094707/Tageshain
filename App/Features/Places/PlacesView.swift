import CoreLocation
import SwiftUI
import TageshainCore

struct PlacesView: View {
    @Environment(AppModel.self) private var model
    @State private var place: Place?
    @State private var rule: LocationRule?

    var body: some View {
        let service = model.location
        List {
            Section("Standortzugriff") {
                LabeledContent("Status", value: PermissionText.location(service.status))
                if service.status == .notDetermined { Button("Standort beim Verwenden erlauben") { service.requestWhenInUse() } }
                if service.status == .denied || service.status == .restricted { OpenSettingsButton() }
                if !service.isPrecise { Label("Für Ortserinnerungen wird der genaue Standort benötigt.", systemImage: "scope").foregroundStyle(.orange) }
                if service.status == .authorizedWhenInUse, model.locationRules.contains(where: { $0.isEnabled && $0.needsBackgroundEvaluation }) {
                    Text("Für Zeitfenster, Wochentage und Mindestabstände muss Tageshain den Ortswechsel im Hintergrund prüfen.").font(.footnote)
                    Button("„Immer“ erlauben") { service.requestAlways() }
                }
            }
            Section("Orte") {
                if model.places.isEmpty { Text("Noch kein Ort gespeichert").foregroundStyle(.secondary) }
                ForEach(model.places) { p in
                    Button { place = p } label: { LabeledContent { if p.isValid { Text(verbatim: "\(Int(p.radius)) m") } else { Text("Ohne Position").foregroundStyle(.orange) } } label: { Label(p.name, systemImage: p.symbol) } }.buttonStyle(.plain)
                }.onDelete { o in
                    let gone = o.map { model.places[$0] }
                    model.delete(model.locationRules.filter { r in gone.contains { $0.id == r.placeID } })
                    model.delete(gone)
                }
                Button("Ort hinzufügen", systemImage: "plus") { place = Place() }
            }
            Section {
                ForEach(model.locationRules) { r in
                    Button { rule = r } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: r.message.isEmpty ? "Erinnerung" : r.message)
                            Text(verbatim: "\(r.event.title): \(model.places.first { $0.id == r.placeID }?.name ?? "Ort fehlt")").font(.footnote).foregroundStyle(.secondary)
                            let active = service.activeRuleIDs.contains(r.id)
                            Label(active ? "Wird überwacht" : r.isEnabled ? "Wird gerade nicht überwacht" : "Ausgeschaltet", systemImage: active ? "antenna.radiowaves.left.and.right" : "pause.circle").font(.caption).foregroundStyle(active ? .green : .secondary)
                        }
                    }.buttonStyle(.plain)
                }.onDelete { o in model.delete(o.map { model.locationRules[$0] }) }
                if !model.places.isEmpty { Button("Regel hinzufügen", systemImage: "plus") { var r = LocationRule(); r.placeID = model.places[0].id; r.minimumIntervalMinutes = 0; rule = r } }
            } header: { Text("Regeln · \(service.activeRuleIDs.count) von höchstens \(RegionPriority.systemLimit) aktiv") } footer: {
                Text("iOS überwacht höchstens 20 Regionen je App. Hohe Priorität und nahe Orte gehen vor. Tageshain speichert keine Bewegungen und überträgt keinen Standort.")
            }
        }
        .themedForm().navigationTitle("Orte")
        .sheet(item: $place) { PlaceEditor(place: $0) }
        .sheet(item: $rule) { LocationRuleEditor(rule: $0) }
    }
}

struct PlaceEditor: View {
    @State var place: Place
    @Environment(AppModel.self) private var model
    @State private var failed = false
    static let presets = [("Zuhause", "house.fill"), ("Arbeit", "briefcase.fill"), ("Therapie", "person.2.fill"), ("Supermarkt", "cart.fill")]

    var body: some View {
        EditorFrame(title: "Ort", canSave: !place.name.isEmpty && place.isValid, onSave: { model.save(place) }) {
            Section {
                TextField("Name", text: $place.name)
                ScrollView(.horizontal) { HStack { ForEach(Self.presets, id: \.0) { name, symbol in Button(name, systemImage: symbol) { place.name = name; place.symbol = symbol }.buttonStyle(.bordered) } } }.scrollIndicators(.hidden)
                SymbolField(symbol: $place.symbol)
            }
            Section {
                Button(model.location.isLocating ? "Standort wird bestimmt …" : "Aktuellen Standort verwenden", systemImage: "location.fill") {
                    Task { if let c = await model.location.currentCoordinate() { place.latitude = c.latitude; place.longitude = c.longitude; failed = false } else { failed = true } }
                }.disabled(model.location.isLocating)
                if failed { Text("Der Standort ist nicht verfügbar. Du kannst die Koordinaten von Hand eintragen.").font(.footnote).foregroundStyle(.orange) }
                coordinate("Breitengrad", $place.latitude)
                coordinate("Längengrad", $place.longitude)
                VStack(alignment: .leading) { Text(verbatim: "Umkreis: \(Int(place.radius)) m"); Slider(value: $place.radius, in: 100...1000, step: 50) { Text("Umkreis") } }
            } header: { Text("Position") } footer: { Text("Vollständig lokal: keine Karten- oder Adresssuche, daher keine Internetverbindung.") }
        }
    }

    private func coordinate(_ title: LocalizedStringKey, _ value: Binding<Double>) -> some View {
        LabeledContent(title) { TextField("0,0", value: value, format: .number.precision(.fractionLength(0...6))).keyboardType(.numbersAndPunctuation).multilineTextAlignment(.trailing) }
    }
}

struct LocationRuleEditor: View {
    @State var rule: LocationRule
    @Environment(AppModel.self) private var model
    var body: some View {
        EditorFrame(title: "Ortsregel", canSave: !rule.message.isEmpty && !rule.weekdays.isEmpty, onSave: save) {
            Section {
                TextField("Woran erinnern? z. B. Schlüssel mitnehmen", text: $rule.message)
                Picker("Ort", selection: $rule.placeID) { ForEach(model.places) { Text(verbatim: $0.name).tag($0.id) } }
                Picker("Auslöser", selection: $rule.event) { ForEach(LocationRule.Event.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }.pickerStyle(.segmented)
                Toggle("Aktiv", isOn: $rule.isEnabled)
                Toggle("Jedes Mal", isOn: $rule.repeats)
                Picker("Einkaufsliste öffnen", selection: $rule.shoppingListID) { Text("Keine").tag(UUID?.none); ForEach(model.shoppingLists.filter { !$0.isArchived }) { Text(verbatim: $0.name).tag(UUID?.some($0.id)) } }
            }
            Section {
                Toggle("Zeitfenster", isOn: $rule.usesTimeWindow)
                if rule.usesTimeWindow { TimeField(title: "Von", time: $rule.windowStart); TimeField(title: "Bis", time: $rule.windowEnd) }
                WeekdayPicker(selection: $rule.weekdays)
                Stepper(rule.minimumIntervalMinutes == 0 ? "Kein Mindestabstand" : "Frühestens nach \(rule.minimumIntervalMinutes) Min. erneut", value: $rule.minimumIntervalMinutes, in: 0...720, step: 15)
                Picker("Priorität", selection: $rule.priority) { ForEach(Priority.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }
            } header: { Text("Filter") } footer: { Text(rule.needsBackgroundEvaluation ? "Diese Filter benötigen den Standortzugriff „Immer“." : "Ohne Filter genügt der Standortzugriff „Beim Verwenden“.") }
        }
    }

    private func save() {
        rule.lastTriggered = nil
        model.save(rule)
        Task { await model.notifications.requestAuthorization() }
        if model.location.status == .notDetermined { model.location.requestWhenInUse() } else if rule.needsBackgroundEvaluation, model.location.status == .authorizedWhenInUse { model.location.requestAlways() }
        model.scheduleSync()
    }
}
