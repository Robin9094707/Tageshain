import SwiftUI
import TageshainCore

/// Eine Fläche, in der das Bild später erscheint, samt allem, was darüber liegt.
struct CropFrame: Identifiable {
    let title: String
    let size: CGSize
    var face = AnyView(Color.clear)
    var id: String { title }
}

/// Bild zuschneiden: verschieben und mit zwei Fingern vergrößern, direkt in der echten Vorschau.
struct PhotoCropper: View {
    let image: UIImage
    let frames: [CropFrame]
    let onSave: (PhotoCrop) -> Void
    @State private var crop: PhotoCrop
    @State private var selected = 0
    @State private var dragStart: PhotoCrop?
    @State private var zoomStart: Double?
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    init(image: UIImage, crop: PhotoCrop, frames: [CropFrame], onSave: @escaping (PhotoCrop) -> Void) {
        self.image = image
        self.frames = frames
        self.onSave = onSave
        _crop = State(initialValue: crop)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                if frames.count > 1 {
                    Picker("Größe", selection: $selected) { ForEach(frames.indices, id: \.self) { Text(verbatim: frames[$0].title).tag($0) } }.pickerStyle(.segmented)
                }
                GeometryReader { geo in stage(in: geo.size) }
                VStack(spacing: 12) {
                    HStack(spacing: 14) {
                        Image(systemName: "minus.magnifyingglass").accessibilityHidden(true)
                        Slider(value: Binding(get: { crop.zoom }, set: { crop = crop.zoomed(to: $0, image: image.size, in: frames[selected].size) }), in: PhotoCrop.zoomRange) { Text("Vergrößerung") }
                            .accessibilityIdentifier("zoom").accessibilityValue(Text(verbatim: String(format: "%.1f-fach", crop.zoom)))
                        Image(systemName: "plus.magnifyingglass").accessibilityHidden(true)
                    }
                    Text(frames.count > 1 ? "Verschiebe das Bild mit dem Finger, vergrößere es mit zwei Fingern. Der Ausschnitt gilt für alle Größen." : "Verschiebe das Bild mit dem Finger, vergrößere es mit zwei Fingern.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding(16).glassEffect(theme.glass, in: .rect(cornerRadius: 26))
            }
            .padding()
            .themedBackground()
            .navigationTitle("Bild zuschneiden").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen", systemImage: "xmark", role: .cancel) { dismiss() } }
                ToolbarItem { Button("Zurücksetzen", systemImage: "arrow.counterclockwise") { Haptics.play(.tap); withAnimation(theme.animation) { crop = PhotoCrop() } }.disabled(crop == PhotoCrop()) }
                ToolbarItem(placement: .confirmationAction) { Button("Übernehmen", systemImage: "checkmark") { onSave(crop); Haptics.play(.success); dismiss() }.accessibilityIdentifier("crop-save") }
            }
        }
        .onChange(of: selected) { Haptics.play(.selection) }
    }

    private func stage(in space: CGSize) -> some View {
        let frame = frames[selected]
        let scale = min(space.width / frame.size.width, space.height / frame.size.height, 1.7)
        let r = crop.layout(image: image.size, in: frame.size)
        let isActive = dragStart != nil || zoomStart != nil
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        let picture = Image(uiImage: image).resizable().frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY).frame(width: frame.size.width, height: frame.size.height, alignment: .topLeading)
        return ZStack {
            // Was außerhalb liegt, bleibt zart sichtbar.
            picture.opacity(isActive ? 0.42 : 0.16)
            picture.clipShape(shape)
            frame.face.frame(width: frame.size.width, height: frame.size.height).clipShape(shape).opacity(isActive ? 0.55 : 1).allowsHitTesting(false)
            if isActive { thirds.stroke(.white.opacity(0.55), lineWidth: 0.75).frame(width: frame.size.width, height: frame.size.height).clipShape(shape).transition(.opacity) }
            shape.strokeBorder(.white.opacity(0.75), lineWidth: 1.5).frame(width: frame.size.width, height: frame.size.height)
        }
        .frame(width: frame.size.width, height: frame.size.height)
        .scaleEffect(scale)
        .frame(width: space.width, height: space.height)
        .contentShape(.rect).clipped()
        .gesture(drag(scale: scale, area: frame.size).simultaneously(with: pinch(area: frame.size)))
        .animation(theme.animation, value: selected).animation(.easeOut(duration: 0.25), value: isActive)
        .accessibilityElement().accessibilityLabel("Bildausschnitt").accessibilityIdentifier("crop-area")
        .accessibilityValue(Text(verbatim: "\(Int((crop.x * 100).rounded())) Prozent waagerecht, \(Int((crop.y * 100).rounded())) Prozent senkrecht"))
        .accessibilityAction(named: "Nach links") { crop = PhotoCrop(x: crop.x - 0.1, y: crop.y, zoom: crop.zoom) }
        .accessibilityAction(named: "Nach rechts") { crop = PhotoCrop(x: crop.x + 0.1, y: crop.y, zoom: crop.zoom) }
        .accessibilityAction(named: "Nach oben") { crop = PhotoCrop(x: crop.x, y: crop.y - 0.1, zoom: crop.zoom) }
        .accessibilityAction(named: "Nach unten") { crop = PhotoCrop(x: crop.x, y: crop.y + 0.1, zoom: crop.zoom) }
    }

    private var thirds: Path {
        let s = frames[selected].size
        return Path { p in
            for i in 1...2 {
                let x = s.width * Double(i) / 3, y = s.height * Double(i) / 3
                p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: s.height))
                p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: s.width, y: y))
            }
        }
    }

    private func drag(scale: Double, area: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                // Während zwei Finger vergrößern, bleibt die Mitte stehen.
                guard zoomStart == nil else { dragStart = nil; return }
                let start = dragStart ?? PhotoCrop(x: crop.x, y: crop.y, zoom: crop.zoom)
                if dragStart == nil { dragStart = start }
                crop = start.moved(dx: value.translation.width / scale, dy: value.translation.height / scale, image: image.size, in: area)
            }
            .onEnded { _ in dragStart = nil }
    }

    private func pinch(area: CGSize) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = zoomStart ?? crop.zoom
                if zoomStart == nil { zoomStart = start; dragStart = nil }
                crop = crop.zoomed(to: start * value.magnification, image: image.size, in: area)
            }
            .onEnded { _ in zoomStart = nil }
    }
}
