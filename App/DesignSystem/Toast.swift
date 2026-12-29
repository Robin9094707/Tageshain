import SwiftUI
import TageshainCore

/// Kurze Bestätigung am oberen Rand, etwa nach dem Stellen eines Weckers.
struct Toast: Identifiable, Equatable {
    let id = UUID()
    var symbol: String
    var title: String
    var text: String
    var colorHex: String
}

struct ToastOverlay: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        VStack {
            if let toast = model.router.toast {
                ToastCapsule(toast: toast).id(toast.id)
                    .onTapGesture { model.router.toast = nil }
                    .transition(theme.animatesDecoration ? .move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.8, anchor: .top)) : .opacity)
                    .task(id: toast.id) {
                        AccessibilityNotification.Announcement("\(toast.title). \(toast.text)").post()
                        try? await Task.sleep(for: .seconds(3.2))
                        if !Task.isCancelled, model.router.toast?.id == toast.id { model.router.toast = nil }
                    }
            }
            Spacer()
        }
        .padding(.top, 6).padding(.horizontal)
        .animation(theme.animatesDecoration ? .spring(duration: 0.55, bounce: 0.32) : .easeOut(duration: 0.2), value: model.router.toast)
    }
}

private struct ToastCapsule: View {
    let toast: Toast
    @Environment(\.theme) private var theme
    @State private var rings = 0

    var body: some View {
        let color = Color(hex: toast.colorHex)
        HStack(spacing: 14) {
            Image(systemName: toast.symbol).font(.title3.weight(.semibold)).foregroundStyle(.white)
                .symbolEffect(.wiggle, options: .repeat(2), value: rings)
                .frame(width: 44, height: 44).background(color.gradient, in: .circle)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: toast.title).font(.headline).lineLimit(1)
                Text(verbatim: toast.text).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            Image(systemName: "checkmark").font(.subheadline.bold()).foregroundStyle(color)
        }
        .padding(10).padding(.trailing, 8).frame(maxWidth: 460)
        .background(Color(.systemBackground).opacity(0.55), in: .rect(cornerRadius: 32))
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 32))
        .shadow(color: .black.opacity(0.14), radius: 16, y: 6)
        .accessibilityElement(children: .combine)
        .onAppear { if theme.animatesDecoration { rings += 1 } }
    }
}
