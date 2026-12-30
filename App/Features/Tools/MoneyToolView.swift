import SwiftUI
import TageshainCore

/// Drei kleine Rechnungen für Restaurant und Laden. Es wird nichts gespeichert.
struct MoneyToolView: View {
    private enum Mode: String, CaseIterable { case split = "Teilen", discount = "Rabatt", compare = "Vergleichen" }
    @Environment(\.theme) private var theme
    @State private var mode: Mode = .split
    @State private var amount = ""
    @State private var tip = 0
    @State private var people = 2
    @State private var price = ""
    @State private var percent = 20.0
    @State private var prices = ["", ""]
    @State private var amounts = ["", ""]
    @FocusState private var isTyping: Bool

    private static func number(_ text: String) -> Double { max(0, Double(text.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)) ?? 0) }
    private static func cents(_ text: String) -> Int { Int((min(number(text), 1_000_000) * 100).rounded()) }
    static func euro(_ cents: Int) -> String { (Decimal(cents) / 100).formatted(.currency(code: "EUR").locale(Locale(identifier: "de_DE"))) }

    var body: some View {
        ScrollView {
            VStack(spacing: theme.spacing) {
                Picker("Rechnung", selection: $mode) { ForEach(Mode.allCases, id: \.self) { Text(verbatim: $0.rawValue).tag($0) } }.pickerStyle(.segmented)
                switch mode {
                case .split: split
                case .discount: discount
                case .compare: compare
                }
            }.padding(.horizontal).padding(.top, 8).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .animation(theme.animation, value: mode)
        .themedBackground().navigationTitle("Teilen & Sparen").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fertig") { isTyping = false } } }
    }

    private var split: some View {
        let result = EverydayMath.split(cents: Self.cents(amount), tipPercent: tip, people: people)
        return VStack(spacing: theme.spacing) {
            answer(Self.euro(result.shares.first ?? 0), "pro Person", result.shares.first != result.shares.last ? "Einzelne zahlen \(Self.euro(result.shares.last ?? 0))" : "Zusammen \(Self.euro(result.total))")
            VStack(spacing: 16) {
                field("Betrag", $amount, unit: "€").accessibilityIdentifier("amount")
                Divider()
                Stepper("\(people) \(people == 1 ? "Person" : "Personen")", value: $people, in: 1...30)
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    Text("Trinkgeld").font(.subheadline)
                    Picker("Trinkgeld", selection: $tip) { ForEach([0, 5, 10, 15], id: \.self) { Text(verbatim: $0 == 0 ? "Ohne" : "\($0) %").tag($0) } }.pickerStyle(.segmented)
                }
            }.card()
        }
    }

    private var discount: some View {
        let result = EverydayMath.discount(cents: Self.cents(price), percent: percent)
        return VStack(spacing: theme.spacing) {
            answer(Self.euro(result.price), "zahlst du", "Du sparst \(Self.euro(result.saved))")
            VStack(spacing: 16) {
                field("Preis", $price, unit: "€")
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    LabeledContent("Rabatt") { Text(verbatim: "\(Int(percent)) %").font(.headline).monospacedDigit() }
                    Slider(value: $percent, in: 0...90, step: 5) { Text("Rabatt") }.onChange(of: percent) { Haptics.play(.selection) }
                }
            }.card()
        }
    }

    private var compare: some View {
        let result = EverydayMath.compare((cents: Self.cents(prices[0]), amount: Self.number(amounts[0])), (cents: Self.cents(prices[1]), amount: Self.number(amounts[1])))
        let text: (String, String) = switch result {
        case .first(let p): ("Packung A", "ist \(p) % günstiger")
        case .second(let p): ("Packung B", "ist \(p) % günstiger")
        case .same: ("Gleich", "beide kosten gleich viel")
        case nil: ("A oder B?", "Preis und Menge eintragen")
        }
        return VStack(spacing: theme.spacing) {
            answer(text.0, text.1, "Bei beiden dieselbe Einheit, zum Beispiel Gramm")
            ForEach(0..<2, id: \.self) { i in
                VStack(alignment: .leading, spacing: 14) {
                    Text(verbatim: i == 0 ? "Packung A" : "Packung B").font(.headline)
                    field("Preis", $prices[i], unit: "€")
                    Divider()
                    field("Menge", $amounts[i], unit: "")
                }.card()
            }
        }
    }

    private func answer(_ value: String, _ label: String, _ detail: String) -> some View {
        VStack(spacing: 4) {
            Text(verbatim: value).font(.system(size: 46, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.5).accessibilityIdentifier("money-result")
            Text(verbatim: label).font(.headline)
            Text(verbatim: detail).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 6).animation(theme.animation, value: value)
        .environment(\.cardTint, nil).card().environment(\.cardTint, Color(hex: "#7A5BB0"))
    }

    private func field(_ title: LocalizedStringKey, _ text: Binding<String>, unit: String) -> some View {
        HStack {
            Text(title)
            TextField("0", text: text).keyboardType(.decimalPad).focused($isTyping).multilineTextAlignment(.trailing).font(.title3.weight(.semibold)).monospacedDigit()
            if !unit.isEmpty { Text(verbatim: unit).foregroundStyle(.secondary) }
        }
    }
}
