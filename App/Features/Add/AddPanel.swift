import SwiftUI
import TageshainCore

/// Ein Plus für alles: auf jeder Hauptseite an derselben Stelle.
struct PlusButton: View {
    /// Ist schon klar, was entstehen soll, öffnet sich gleich das Formular.
    var direct: QuickAction?
    @Environment(AppModel.self) private var model
    var body: some View {
        FloatingAddButton(label: direct.map { "\($0.title) hinzufügen" } ?? "Hinzufügen") { if let direct { model.add(direct) } else { model.router.isAdding = true } }
            .opacity(model.router.isAdding ? 0 : 1)
    }
}

/// Auswahl, was hinzugefügt werden soll. Der gewählte Tag der Planung wird übernommen.
struct AddPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isOpen = false

    private static let main: [QuickAction] = [.reminder, .event, .alarm, .shopping, .timer, .therapy]
    private static let more: [QuickAction] = [.routine, .commitment, .countdown, .departure, .lastTime, .storedThing]

    static func color(_ action: QuickAction) -> Color {
        let hex = switch action {
        case .reminder: "#3E7D5A"
        case .event: "#3B6FB5"
        case .alarm: "#C07A2C"
        case .shopping: "#2F8F9D"
        case .timer: "#C4506A"
        case .therapy: "#6C63C7"
        case .routine: "#B0852B"
        case .commitment: "#2F8F9D"
        case .countdown: "#7A5BB0"
        case .departure: "#3B6FB5"
        case .lastTime: "#3E7D5A"
        case .storedThing: "#8A6A4F"
        default: "#5A6B7B"
        }
        return Color(hex: hex)
    }

    var body: some View {
        let isSimple = model.settings.simpleMode
        let main = Self.main.filter { model.isAvailable($0) && (!isSimple || $0 != .timer) }
        ZStack(alignment: .bottom) {
            Rectangle().fill(.ultraThinMaterial).overlay { ThemedBackground().opacity(0.4) }.ignoresSafeArea()
                .onTapGesture { close() }.accessibilityHidden(true)
            ViewThatFits(in: .vertical) {
                panel(main, isSimple)
                ScrollView { panel(main, isSimple) }.scrollIndicators(.hidden)
            }
            .frame(maxWidth: 520).padding(.horizontal, 14).padding(.bottom, 10)
            .scaleEffect(isOpen ? 1 : 0.86, anchor: .bottomTrailing).opacity(isOpen ? 1 : 0).blur(radius: isOpen ? 0 : 8)
        }
        .accessibilityAddTraits(.isModal).accessibilityAction(.escape) { close() }
        .onAppear { withAnimation(theme.animatesDecoration ? .smooth(duration: 0.42, extraBounce: 0.12) : nil) { isOpen = true } }
    }

    private func panel(_ main: [QuickAction], _ isSimple: Bool) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hinzufügen").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    if model.addingDay != model.today { Text(verbatim: "Für \(GermanText.long(model.addingDay))").font(.subheadline).foregroundStyle(.secondary) }
                }
                Spacer()
                Button("Schließen", systemImage: "xmark") { close() }.labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(.circle).accessibilityIdentifier("close-add")
            }
            if isSimple || typeSize.isAccessibilitySize {
                VStack(spacing: 10) { ForEach(Array(main.enumerated()), id: \.element) { i, a in row(a, i) } }
                if !isSimple { VStack(spacing: 10) { ForEach(Array(Self.more.enumerated()), id: \.element) { i, a in row(a, i + main.count) } } }
            } else {
                grid(main, 0, isLarge: true)
                Divider().opacity(0.6)
                grid(Self.more, main.count, isLarge: false)
            }
            if model.router.tab == .lists, model.router.listSection == 1 { wide("Neue Einkaufsliste", "cart.badge.plus") {
                var list = ShoppingList(name: "")
                list.createdAt = .now
                model.router.sheet = .shoppingList(list)
            } }
            if model.settings.assistantEnabled, !isSimple { wide("In einem Satz eintragen", "wand.and.stars") { model.router.sheet = .assistant } }
        }
        .padding(20)
        .glassEffect(theme.glass, in: .rect(cornerRadius: 34))
    }

    private func grid(_ actions: [QuickAction], _ offset: Int, isLarge: Bool) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
            ForEach(Array(actions.enumerated()), id: \.element) { i, action in
                Button { choose(action) } label: {
                    VStack(spacing: 8) {
                        Image(systemName: action.symbol).font(isLarge ? .title2.weight(.semibold) : .body.weight(.semibold))
                            .foregroundStyle(isLarge ? .white : Self.color(action).mix(with: .primary, by: 0.15))
                            .frame(width: isLarge ? 54 : 42, height: isLarge ? 54 : 42)
                            .background(isLarge ? AnyShapeStyle(Self.color(action).gradient) : AnyShapeStyle(Self.color(action).opacity(0.18)), in: .circle)
                        Text(verbatim: action.title).font(isLarge ? .subheadline.weight(.semibold) : .caption.weight(.medium)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity, minHeight: isLarge ? 104 : 82, alignment: .top).contentShape(.rect)
                }
                .buttonStyle(.soft).modifier(Entrance(isOpen: isOpen, index: offset + i))
                .accessibilityLabel("\(action.title) hinzufügen").accessibilityIdentifier("add-\(action.rawValue)")
            }
        }
    }

    private func row(_ action: QuickAction, _ index: Int) -> some View {
        Button { choose(action) } label: {
            HStack(spacing: 16) {
                Image(systemName: action.symbol).font(.title2.weight(.semibold)).foregroundStyle(.white).frame(width: 52, height: 52).background(Self.color(action).gradient, in: .circle)
                Text(verbatim: action.title).font(.title3.weight(.semibold))
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .padding(10).background(Color(.secondarySystemGroupedBackground).opacity(0.7), in: .rect(cornerRadius: 24)).contentShape(.rect)
        }
        .buttonStyle(.soft).modifier(Entrance(isOpen: isOpen, index: index))
        .accessibilityLabel("\(action.title) hinzufügen").accessibilityIdentifier("add-\(action.rawValue)")
    }

    private func wide(_ title: LocalizedStringKey, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.play(.tap); model.router.isAdding = false; action() } label: { Label(title, systemImage: symbol).fontWeight(.semibold).frame(maxWidth: .infinity) }
            .buttonStyle(.glass).controlSize(.large)
    }

    private func choose(_ action: QuickAction) { Haptics.play(.tap); model.add(action) }
    private func close() { Haptics.play(.tap); model.router.isAdding = false }
}

/// Einträge erscheinen kurz nacheinander.
private struct Entrance: ViewModifier {
    let isOpen: Bool
    let index: Int
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View {
        content.opacity(isOpen ? 1 : 0).offset(y: isOpen ? 0 : 18)
            .animation(theme.animatesDecoration ? .smooth(duration: 0.4).delay(Double(index) * 0.022) : nil, value: isOpen)
    }
}
