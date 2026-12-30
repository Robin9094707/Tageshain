import SwiftUI
import TageshainCore

/// Kleine Helfer für den Alltag.
struct ToolboxView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isOpen = false

    private var tools: [(target: MoreTarget, title: String, detail: String, symbol: String, hex: String)] {
        let readings = model.levelReadings.count, counters = model.counters.count
        return [
            (.level, "Wasserwaage", readings == 0 ? "Messen und merken" : readings == 1 ? "1 Messung" : "\(readings) Messungen", "level.fill", "#2F8F9D"),
            (.ruler, "Lineal", "Kleines schnell messen", "ruler.fill", "#C07A2C"),
            (.counters, "Zähler", counters == 0 ? "Mitzählen, was zählt" : counters == 1 ? "1 Zähler" : "\(counters) Zähler", "plusminus", "#3E7D5A"),
            (.money, "Teilen & Sparen", "Rechnung, Rabatt, Preisvergleich", "eurosign", "#7A5BB0"),
            (.decision, "Entscheider", "Wenn du dich nicht entscheiden kannst", "dice.fill", "#C4506A")
        ]
    }

    var body: some View {
        ScrollView {
            let all = tools
            VStack(spacing: theme.spacing) {
                tile(all[0], isWide: true).modifier(Rise(isOpen: isOpen, index: 0))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: theme.spacing, alignment: .top), count: typeSize.isAccessibilitySize ? 1 : 2), spacing: theme.spacing) {
                    ForEach(Array(all.dropFirst().enumerated()), id: \.element.target) { i, tool in tile(tool, isWide: false).modifier(Rise(isOpen: isOpen, index: i + 1)) }
                }
            }.padding(.horizontal).padding(.top, 8).padding(.bottom, 24)
        }
        .themedBackground().navigationTitle("Werkzeugkasten").navigationBarTitleDisplayMode(.inline)
        .onAppear { isOpen = true }
    }

    private func tile(_ tool: (target: MoreTarget, title: String, detail: String, symbol: String, hex: String), isWide: Bool) -> some View {
        let color = Color(hex: tool.hex)
        return Button { Haptics.play(.tap); model.router.morePath.append(tool.target) } label: {
            let icon = Image(systemName: tool.symbol).font(.title2.weight(.semibold)).foregroundStyle(.white).frame(width: 52, height: 52).background(color.gradient, in: .circle).accessibilityHidden(true)
            let text = VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: tool.title).font(.headline)
                Text(verbatim: tool.detail).font(.footnote).foregroundStyle(.secondary).lineLimit(2, reservesSpace: !isWide)
            }.multilineTextAlignment(.leading)
            Group {
                if isWide { HStack(spacing: 16) { icon; text; Spacer(minLength: 0); Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary) } } else {
                    VStack(alignment: .leading, spacing: 14) { icon; text }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }.card()
        }
        .buttonStyle(.soft).environment(\.cardTint, color).accessibilityElement(children: .combine).accessibilityIdentifier("tool-\(tool.target)")
    }
}

private struct Rise: ViewModifier {
    let isOpen: Bool
    let index: Int
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View {
        content.opacity(isOpen ? 1 : 0).offset(y: isOpen ? 0 : 18).animation(theme.animatesDecoration ? .smooth(duration: 0.45).delay(Double(index) * 0.05) : nil, value: isOpen)
    }
}
