import SwiftUI

/// Inhalte steigen beim Wechsel in einen Bereich kurz und leise auf, statt plötzlich da zu sein.
private struct Arrival: ViewModifier {
    let tab: Router.Tab
    let order: Int
    let scale: Double
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var runs = 0
    /// Falsch nur bis zum ersten Bild. Eine frisch entstandene Ansicht beginnt so unsichtbar statt kurz voll da zu sein.
    @State private var isSettled = false

    private var isFirstArrival: Bool { theme.animatesDecoration && model.router.tab == tab && Date.now.timeIntervalSince(model.router.arrivedAt) < 1.5 }

    func body(content: Content) -> some View {
        content
            .opacity(!isSettled && isFirstArrival ? 0 : 1)
            .keyframeAnimator(initialValue: 1.0, trigger: runs) { view, value in
                view.opacity(value).scaleEffect(scale + (1 - scale) * value, anchor: .top).offset(y: (1 - value) * 22)
            } keyframes: { _ in
                KeyframeTrack {
                    MoveKeyframe(0)
                    LinearKeyframe(0, duration: 0.01 + Double(order) * 0.045)
                    CubicKeyframe(1, duration: 0.5)
                }
            }
            .onChange(of: model.router.arrivals) { if model.router.tab == tab { play() } }
            // Beim ersten Öffnen eines Bereichs gibt es die Ansicht beim Wechsel noch nicht. Erst nach dem ersten Bild bemerkt der Ablauf seinen Auslöser.
            .task {
                guard !isSettled else { return }
                let isFirst = isFirstArrival
                if isFirst { try? await Task.sleep(for: .milliseconds(20)) }
                isSettled = true
                if isFirst, runs == 0 { play() }
            }
    }

    private func play() { if theme.animatesDecoration { runs += 1 } }
}

extension View {
    /// `order` staffelt mehrere Elemente, `from` ist die Anfangsgröße.
    func arrival(_ tab: Router.Tab, order: Int = 0, from scale: Double = 0.975) -> some View { modifier(Arrival(tab: tab, order: order, scale: scale)) }
}
