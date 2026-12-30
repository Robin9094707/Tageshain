import SwiftUI
import TageshainCore
import UIKit

/// Lineal am linken Bildschirmrand, mit einer Bank- oder Gesundheitskarte abgleichbar.
struct RulerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var mark: CGFloat = 0
    @State private var start: CGFloat?
    @State private var isCalibrating = false

    /// Bildschirmpunkte je Millimeter, aus der Pixeldichte des Geräts.
    private static var standard: CGFloat {
        let screen = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen
        guard let screen else { return 6.04 }
        let pixels = min(screen.nativeBounds.width, screen.nativeBounds.height), points = min(screen.bounds.width, screen.bounds.height)
        let density: CGFloat = screen.scale < 2.5 ? 326 : pixels == 1080 ? 476 : 460
        return points / (pixels / density * 25.4)
    }

    var body: some View {
        let unit = Self.standard * model.settings.rulerScale
        GeometryReader { geo in
            let height = geo.size.height
            let y = min(max(mark == 0 ? unit * 50 : mark, 0), height - 1)
            ZStack(alignment: .topLeading) {
                scale(unit, height)
                Rectangle().fill(theme.accent.opacity(0.10)).frame(height: y).allowsHitTesting(false)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(verbatim: (y / unit / 10).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "de_DE"))) + " cm").font(.system(size: 52, weight: .bold, design: .rounded)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1).accessibilityIdentifier("ruler-value")
                    Text(verbatim: "\(Int((y / unit).rounded())) mm").font(.headline).foregroundStyle(.secondary).monospacedDigit()
                    Text("Lege den Gegenstand oben an und ziehe die Linie an sein Ende.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.trailing).padding(.top, 8)
                    Button("Abgleichen", systemImage: "creditcard") { Haptics.play(.tap); isCalibrating = true }.buttonStyle(.glass).padding(.top, 6)
                }
                .padding(.trailing, 20).padding(.leading, 120).padding(.vertical, 32)
                // Die Anzeige weicht der Messlinie aus.
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: y < height / 2 ? .bottomTrailing : .topTrailing)
                .animation(theme.animation, value: y < height / 2)
                HStack(spacing: 0) {
                    Rectangle().fill(theme.accent).frame(height: 2)
                    Image(systemName: "arrow.up.and.down").font(.footnote.weight(.bold)).foregroundStyle(.white).frame(width: 44, height: 34).background(theme.accent.gradient, in: .capsule).padding(.trailing, 14)
                }
                .frame(height: 44).contentShape(.rect).offset(y: y - 22)
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global).onChanged { g in
                    let from = start ?? y
                    start = from
                    let new = min(max(from + g.translation.height, 1), height - 1)
                    if Int(new / unit) != Int(y / unit) { Haptics.play(.selection) }
                    mark = new
                }.onEnded { _ in start = nil })
                .accessibilityElement().accessibilityLabel("Messlinie").accessibilityValue("\(Int((y / unit).rounded())) Millimeter")
                .accessibilityAdjustableAction { mark = min(max(y + ($0 == .increment ? unit : -unit), 1), height - 1) }
            }
        }
        .themedBackground().navigationTitle("Lineal").navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .sheet(isPresented: $isCalibrating) { RulerCalibration(standard: Self.standard, scale: model.settings.rulerScale) }
    }

    private func scale(_ unit: CGFloat, _ height: CGFloat) -> some View {
        Canvas { context, size in
            for mm in 0...max(0, Int(size.height / unit)) {
                let y = CGFloat(mm) * unit, length: CGFloat = mm % 10 == 0 ? 56 : mm % 5 == 0 ? 40 : 24
                context.fill(Path(CGRect(x: 0, y: y, width: length, height: mm % 10 == 0 ? 1.5 : 1)), with: .color(.primary.opacity(mm % 10 == 0 ? 0.9 : 0.5)))
                if mm % 10 == 0, mm > 0 { context.draw(Text(verbatim: "\(mm / 10)").font(.system(.headline, design: .rounded)).monospacedDigit(), at: CGPoint(x: 72, y: y)) }
            }
        }.frame(height: height).accessibilityHidden(true)
    }
}

private struct RulerCalibration: View {
    let standard: CGFloat
    @State var scale: Double
    @Environment(AppModel.self) private var model

    var body: some View {
        EditorFrame(title: "Lineal abgleichen", onSave: { model.updateSettings { $0.rulerScale = scale } }) {
            Section {
                // Kurze Seite einer genormten Karte: 53,98 mm.
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.tint.opacity(0.2)).strokeBorder(.tint, lineWidth: 1.5)
                    .overlay { VStack(spacing: 8) { Image(systemName: "creditcard.fill").font(.title); Text("Kurze Seite der Karte").font(.footnote.weight(.medium)) }.foregroundStyle(.tint) }
                    .frame(width: 53.98 * standard * scale, height: 170).frame(maxWidth: .infinity)
                Slider(value: $scale, in: 0.88...1.12, step: 0.002) { Text("Breite") } minimumValueLabel: { Image(systemName: "minus") } maximumValueLabel: { Image(systemName: "plus") }
                Button("Standardmaß") { scale = 1; Haptics.play(.tap) }.disabled(scale == 1)
            } footer: { Text("Halte eine Bank- oder Gesundheitskarte hochkant auf den Bildschirm und schiebe den Regler, bis die Breite genau passt.") }
        }
    }
}
