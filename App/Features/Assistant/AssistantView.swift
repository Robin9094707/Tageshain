import SwiftUI
import TageshainCore

struct AssistantView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var service = AssistantService()
    @State private var input = ""
    static let examples = ["Was steht heute noch an?", "Wann klingelt mein nächster Wecker?", "Erinnere mich morgen um 18 Uhr an die Wäsche", "Stelle montags bis freitags um 6 Uhr einen Wecker, außer an Feiertagen", "Welche freien Zeitfenster habe ich heute?"]

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Label(AssistantService.modelState.text, systemImage: AssistantService.modelState == .available ? "apple.intelligence" : "iphone").font(.footnote).foregroundStyle(.secondary)
                        if service.messages.isEmpty {
                            ForEach(Self.examples, id: \.self) { e in Button { send(e) } label: { Text(verbatim: e).multilineTextAlignment(.leading) }.buttonStyle(.glass) }
                        }
                        ForEach(service.messages) { m in bubble(m).id(m.id) }
                        if service.isThinking { ProgressView("Denkt lokal nach …") }
                    }.padding().frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: service.messages.count) { if let id = service.messages.last?.id { withAnimation(theme.animation) { proxy.scrollTo(id, anchor: .bottom) } } }
            }
            .themedBackground().navigationTitle("Hain-Assistent").navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                HStack {
                    TextField("Frag oder plane etwas", text: $input, axis: .vertical).lineLimit(1...4).onSubmit { send(input) }
                    Button("Senden", systemImage: "arrow.up.circle.fill") { send(input) }.labelStyle(.iconOnly).font(.title2).disabled(input.isEmpty || service.isThinking)
                }.padding(14).glassEffect(theme.glass.interactive(), in: .rect(cornerRadius: 24)).padding()
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { dismiss() } } }
        }
    }

    private func send(_ text: String) { input = ""; Task { await service.send(text, model: model) } }

    private func bubble(_ m: AssistantService.Message) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: m.text)
            if let action = m.action, !m.isDone {
                Text(verbatim: action.summary).font(.callout.weight(.medium))
                HStack {
                    Button("Bestätigen", systemImage: "checkmark") { service.confirm(m.id, model: model) }.buttonStyle(.glassProminent)
                    Button("Verwerfen") { service.dismiss(m.id) }.buttonStyle(.glass)
                }
            }
        }
        .padding(14)
        .background(m.role == .user ? AnyShapeStyle(theme.accent.opacity(0.2)) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)), in: .rect(cornerRadius: 20))
        .frame(maxWidth: .infinity, alignment: m.role == .user ? .trailing : .leading)
    }
}
