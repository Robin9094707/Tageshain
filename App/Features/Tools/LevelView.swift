import SwiftUI
import TageshainCore
import UIKit

enum LevelText {
    static func degrees(_ value: Double) -> String { (abs(value) < 0.05 ? 0 : value).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "de_DE"))) + "°" }
    static func percent(_ value: Double) -> String { LevelAngles.percent(value).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "de_DE"))) + " %" }
    static func perMeter(_ value: Double) -> String { (LevelAngles.percent(value) * 10).formatted(.number.precision(.fractionLength(0)).locale(Locale(identifier: "de_DE"))) + " mm" }
    static func date(_ date: Date) -> String { "\(GermanText.long(Day(date))), \(TimeOfDay(date).text) Uhr" }
}

struct LevelView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var motion = MotionService()
    @State private var zero: LevelAngles?
    @State private var held: LevelAngles?
    @State private var editing: LevelReading?

    var body: some View {
        let reference = model.router.levelReference
        let raw = held ?? motion.angles
        let shown = raw?.relative(to: reference?.angles ?? zero)
        let isRelative = raw.map { r in (reference?.angles ?? zero).map { $0.mode == r.mode } ?? false } ?? false
        ScrollView {
            VStack(spacing: theme.spacing) {
                if let shown {
                    dial(shown, isRelative: isRelative)
                    controls(raw ?? shown, shown, isRelative: isRelative)
                } else if !motion.isAvailable {
                    EmptyHint(title: "Kein Lagesensor", symbol: "level", text: "Dieses Gerät kann seine Neigung nicht messen.")
                }
                Label {
                    Text("Gut für den Alltag. Für wichtige Messungen nimm bitte eine echte Wasserwaage. Hülle und Kamera können das Ergebnis leicht verfälschen: Am genauesten ist eine Längskante, für Flächen hilft vorher ein Nullpunkt auf einer sicher geraden Unterlage.")
                } icon: { Image(systemName: "info.circle.fill").foregroundStyle(.tint) }
                    .font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).card()
                readings
            }.padding(.horizontal).padding(.top, 8).padding(.bottom, 24)
        }
        .animation(theme.animation, value: isRelative)
        .themedBackground().navigationTitle("Wasserwaage").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { LevelReadingEditor(reading: $0) }
        .onAppear { motion.start(); UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { motion.stop(); UIApplication.shared.isIdleTimerDisabled = false; model.router.levelReference = nil }
        .onChange(of: shown?.isLevel) { old, new in if new == true, old != nil, held == nil { Haptics.play(.success) } }
    }

    // MARK: Anzeige

    private func dial(_ a: LevelAngles, isRelative: Bool) -> some View {
        let color = a.isLevel ? Color.green : theme.accent
        return VStack(spacing: 16) {
            LevelDial(angles: a, color: color).aspectRatio(1, contentMode: .fit).frame(maxWidth: 270)
            VStack(spacing: 2) {
                Text(verbatim: LevelText.degrees(a.total)).font(.system(size: 54, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(a.isLevel ? AnyShapeStyle(.green) : AnyShapeStyle(.primary)).accessibilityIdentifier("level-value")
                Text(verbatim: hint(a, isRelative: isRelative)).font(.subheadline.weight(.medium)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            HStack(alignment: .top, spacing: 0) {
                value("Gefälle", LevelText.percent(a.total))
                Divider().frame(height: 34)
                value("je Meter", LevelText.perMeter(a.total))
                Divider().frame(height: 34)
                if a.mode == .flat { value("Quer / Längs", "\(LevelText.degrees(a.x)) / \(LevelText.degrees(a.y))") } else { value("Auflage", a.mode.title) }
            }
        }
        .frame(maxWidth: .infinity).card()
        .animation(theme.animatesDecoration ? .smooth(duration: 0.3) : nil, value: a.isLevel)
    }

    private func value(_ title: LocalizedStringKey, _ text: String) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: text).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }

    private func hint(_ a: LevelAngles, isRelative: Bool) -> String {
        if let title = model.router.levelReference.map({ $0.title.isEmpty ? "Messung" : $0.title }), isRelative { return a.isLevel ? "Genau wie „\(title)“" : "Abweichung von „\(title)“" }
        if a.isLevel { return isRelative ? "Entspricht deinem Nullpunkt" : "Im Lot" }
        if a.mode == .edge { return a.x > 0 ? "Rechte Seite etwas anheben" : "Linke Seite etwas anheben" }
        if abs(a.x) >= abs(a.y) { return a.x > 0 ? "Rechts etwas anheben" : "Links etwas anheben" }
        return a.y > 0 ? "Oben etwas anheben" : "Unten etwas anheben"
    }

    private func controls(_ raw: LevelAngles, _ shown: LevelAngles, isRelative: Bool) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button { Haptics.play(.toggle); held = held == nil ? raw : nil } label: { Label(held == nil ? "Anhalten" : "Weiter", systemImage: held == nil ? "pause.fill" : "play.fill").frame(maxWidth: .infinity) }.contentTransition(.symbolEffect(.replace))
                if isRelative {
                    Button { Haptics.play(.tap); zero = nil; model.router.levelReference = nil } label: { Label("Zurücksetzen", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity) }
                } else {
                    Button { Haptics.play(.tap); zero = raw } label: { Label("Nullpunkt", systemImage: "scope").frame(maxWidth: .infinity) }.accessibilityHint("Misst ab jetzt gegenüber der aktuellen Lage")
                }
            }.buttonStyle(.glass)
            Button { Haptics.play(.tap); editing = LevelReading(shown, isRelative: isRelative, at: .now) } label: { Label("Messung sichern", systemImage: "square.and.arrow.down").fontWeight(.semibold).frame(maxWidth: .infinity) }
                .buttonStyle(.glassProminent).accessibilityIdentifier("save-reading")
        }.controlSize(.large).lineLimit(1).minimumScaleFactor(0.8)
    }

    // MARK: Gesichertes

    @ViewBuilder
    private var readings: some View {
        let all = model.levelReadings.sorted { $0.measuredAt > $1.measuredAt }
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                CardHeader(title: "Gesicherte Messungen", symbol: "tray.full.fill")
                ForEach(all) { r in
                    Button { Haptics.play(.tap); editing = r } label: {
                        HStack(spacing: 14) {
                            MiniDial(angles: r.angles).frame(width: 42, height: 42)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: r.title.isEmpty ? "Messung" : r.title).font(.body.weight(.semibold)).lineLimit(1)
                                Text(verbatim: [r.place, "\(GermanText.relative(Day(r.measuredAt), today: model.today)), \(TimeOfDay(r.measuredAt).text)"].filter { !$0.isEmpty }.joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            Text(verbatim: LevelText.degrees(r.angles.total)).font(.system(.title3, design: .rounded, weight: .bold)).monospacedDigit()
                        }.contentShape(.rect)
                    }
                    .buttonStyle(.soft).accessibilityElement(children: .combine)
                    .contextMenu {
                        Button("Damit vergleichen", systemImage: "arrow.left.arrow.right") { model.router.levelReference = r; held = nil }
                        Button("Löschen", systemImage: "trash", role: .destructive) { model.delete(r) }
                    }
                }
            }.card().animation(theme.animation, value: all.map(\.id))
        }
    }
}

/// Fläche: Blase im Kreis. Kante: Horizont mit Hügeln, der waagerecht bleibt.
private struct LevelDial: View {
    let angles: LevelAngles
    let color: Color
    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                if angles.mode == .flat { bubble(s) } else { horizon(s) }
                Circle().strokeBorder(color.opacity(0.7), lineWidth: 3)
            }
            .frame(width: s, height: s).frame(maxWidth: .infinity)
        }
        .accessibilityElement().accessibilityLabel("Wasserwaage").accessibilityValue(Text(verbatim: "\(LevelText.degrees(angles.total)), \(angles.mode.title)"))
    }

    private func bubble(_ s: CGFloat) -> some View {
        let size = s * 0.24, reach = (s - size) / 2 - 6
        // Nahe der Mitte feiner, damit auch kleine Neigungen sichtbar sind. Die Blase wandert nach oben, also zur höheren Seite.
        let strength = min((angles.total / 20).squareRoot(), 1), length = max((angles.x * angles.x + angles.y * angles.y).squareRoot(), 0.0001)
        return ZStack {
            Circle().fill(RadialGradient(colors: [color.opacity(0.10), color.opacity(0.32)], center: .center, startRadius: 0, endRadius: s / 2))
            ForEach([0.29, 0.55, 0.8], id: \.self) { r in Circle().stroke(color.opacity(r == 0.29 ? 0.8 : 0.25), lineWidth: r == 0.29 ? 2 : 1).frame(width: s * r, height: s * r) }
            Rectangle().fill(color.opacity(0.22)).frame(width: s * 0.94, height: 1)
            Rectangle().fill(color.opacity(0.22)).frame(width: 1, height: s * 0.94)
            Circle().fill(RadialGradient(colors: [.white.opacity(0.95), color.opacity(0.75)], center: .init(x: 0.35, y: 0.28), startRadius: 1, endRadius: size * 0.75))
                .overlay { Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1) }
                .frame(width: size, height: size).shadow(color: .black.opacity(0.18), radius: 8, y: 4)
                .offset(x: -angles.x / length * strength * reach, y: angles.y / length * strength * reach)
        }
    }

    private func horizon(_ s: CGFloat) -> some View {
        ZStack {
            ZStack {
                LinearGradient(colors: Sky.colors(theme.hour), startPoint: .top, endPoint: .bottom)
                Rectangle().fill(color.gradient).frame(width: s * 1.6, height: s).offset(y: s / 2)
                Rectangle().fill(.white.opacity(0.9)).frame(width: s * 1.6, height: 2)
            }
            .frame(width: s * 1.6, height: s * 1.6).rotationEffect(.degrees(-angles.x))
            HStack { mark; Spacer(); mark }.frame(width: s * 0.9)
            Circle().strokeBorder(.white, lineWidth: 2).frame(width: 18, height: 18)
        }
        .frame(width: s, height: s).clipShape(.circle)
    }

    private var mark: some View { Capsule().fill(.white).frame(width: 34, height: 4).shadow(color: .black.opacity(0.3), radius: 2) }
}

private struct MiniDial: View {
    let angles: LevelAngles
    var body: some View {
        let color = angles.isLevel ? Color.green : Color(hex: "#2F8F9D")
        ZStack {
            Circle().fill(color.opacity(0.16))
            if angles.mode == .edge { Capsule().fill(color).frame(width: 26, height: 3).rotationEffect(.degrees(-min(max(angles.x * 3, -45), 45))) } else {
                Circle().stroke(color.opacity(0.5), lineWidth: 1).frame(width: 18, height: 18)
                Circle().fill(color).frame(width: 10, height: 10).offset(x: -min(max(angles.x * 2, -11), 11), y: min(max(angles.y * 2, -11), 11))
            }
        }.accessibilityHidden(true)
    }
}

struct LevelReadingEditor: View {
    @State var reading: LevelReading
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var failed = false
    private static let ideas = ["Regal", "Bild", "Tisch", "Waschmaschine", "Boden"]

    private var exists: Bool { model.levelReadings.contains { $0.id == reading.id } }

    var body: some View {
        let places = Array(Set(model.levelReadings.map(\.place) + model.places.map(\.name)).filter { !$0.isEmpty && $0 != reading.place }).sorted().prefix(8)
        let a = reading.angles
        EditorFrame(title: exists ? "Messung" : "Messung sichern", onSave: { model.save(reading) }) {
            Section {
                HStack(spacing: 16) {
                    MiniDial(angles: a).scaleEffect(1.35).frame(width: 60, height: 60)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: LevelText.degrees(a.total)).font(.system(.largeTitle, design: .rounded, weight: .bold)).monospacedDigit()
                        Text(verbatim: a.isLevel ? "Im Lot" : "\(LevelText.percent(a.total)) · \(LevelText.perMeter(a.total)) je Meter").font(.subheadline).foregroundStyle(.secondary)
                    }
                }.padding(.vertical, 4).accessibilityElement(children: .combine)
                LabeledContent("Gemessen", value: LevelText.date(reading.measuredAt))
                LabeledContent("Auflage", value: a.mode.title)
                if a.mode == .flat { LabeledContent("Quer / Längs", value: "\(LevelText.degrees(a.x)) / \(LevelText.degrees(a.y))") }
                if reading.isRelative { Text("Gemessen gegenüber einem eigenen Nullpunkt.").font(.footnote).foregroundStyle(.secondary) }
            }
            Section("Was hast du gemessen?") {
                TextField("Zum Beispiel Regal", text: $reading.title).accessibilityIdentifier("title")
                if reading.title.isEmpty { suggestions(Self.ideas) { reading.title = $0 } }
                TextField("Notiz", text: $reading.note, axis: .vertical)
            }
            Section {
                TextField("Zum Beispiel Wohnzimmer", text: $reading.place).accessibilityIdentifier("place")
                if !places.isEmpty { suggestions(Array(places)) { reading.place = $0 } }
                if let lat = reading.latitude, let lon = reading.longitude {
                    LabeledContent("Position", value: Self.coordinate(lat, lon))
                    if let near = Place.nearest(latitude: lat, longitude: lon, in: model.places) { LabeledContent("In der Nähe von", value: near.name) }
                    Button("Position entfernen", systemImage: "location.slash", role: .destructive) { reading.latitude = nil; reading.longitude = nil }
                } else {
                    Button(model.location.isLocating ? "Standort wird bestimmt …" : "Aktuellen Standort vermerken", systemImage: "location.fill") { locate() }.disabled(model.location.isLocating)
                }
                if failed { Text("Der Standort ist nicht verfügbar. Trage den Ort einfach von Hand ein.").font(.footnote).foregroundStyle(.orange) }
            } header: { Text("Wo war das?") } footer: { Text("Freiwillig. Die ungefähre Position bleibt nur auf deinem iPhone.") }
            if exists {
                Section {
                    Button("Jetzt damit vergleichen", systemImage: "arrow.left.arrow.right") { model.router.levelReference = reading; dismiss() }
                    Button("Messung löschen", systemImage: "trash", role: .destructive) { model.delete(reading); dismiss() }
                } footer: { Text("Beim Vergleichen zeigt die Wasserwaage null, sobald etwas genauso geneigt ist wie hier.") }
            }
        }
    }

    private static func coordinate(_ lat: Double, _ lon: Double) -> String {
        let f = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(4)).locale(Locale(identifier: "de_DE"))
        return "\(abs(lat).formatted(f))° \(lat >= 0 ? "N" : "S"), \(abs(lon).formatted(f))° \(lon >= 0 ? "O" : "W")"
    }

    private func suggestions(_ list: [String], _ choose: @escaping (String) -> Void) -> some View {
        ScrollView(.horizontal) { HStack { ForEach(list, id: \.self) { s in Button(s) { choose(s); Haptics.play(.selection) }.buttonStyle(.bordered).buttonBorderShape(.capsule) } } }.scrollIndicators(.hidden)
    }

    private func locate() {
        Task {
            guard let c = await model.location.currentCoordinate() else { failed = true; return }
            failed = false
            reading.latitude = c.latitude
            reading.longitude = c.longitude
            if reading.place.isEmpty, let near = Place.nearest(latitude: c.latitude, longitude: c.longitude, in: model.places) { reading.place = near.name }
            Haptics.play(.selection)
        }
    }
}
