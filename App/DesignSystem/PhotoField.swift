import ImageIO
import PhotosUI
import SwiftUI
import TageshainCore

enum PhotoTool {
    @MainActor static let cache = NSCache<NSUUID, UIImage>()

    /// Verkleinert ein Bild und schreibt es neu. Dabei entfallen Aufnahmeort und alle anderen Aufnahmedaten.
    static func jpeg(from data: Data, maxPixel: Int) -> Data? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: maxPixel] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: image).jpegData(compressionQuality: 0.82)
    }
}

/// Bildauswahl über die Systemansicht. Tageshain sieht nur das ausgewählte Bild und braucht keine Foto-Erlaubnis.
struct PhotoField: View {
    @Binding var photoID: UUID?
    @Binding var focus: Double
    /// Neues Bild; wird erst mit dem Eintrag gesichert.
    @Binding var draft: StoredPhoto?
    @State private var selection: PhotosPickerItem?
    @State private var isLoading = false
    @State private var failed = false

    var body: some View {
        PhotosPicker(selection: $selection, matching: .images) {
            Label(photoID == nil ? "Eigenes Bild wählen" : "Bild ändern", systemImage: "photo.badge.plus")
        }
        .overlay(alignment: .trailing) { if isLoading { ProgressView() } }
        .onChange(of: selection) { _, item in
            guard let item else { return }
            isLoading = true
            failed = false
            Task {
                defer { isLoading = false; selection = nil }
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let jpeg = await Task.detached(operation: { PhotoTool.jpeg(from: data, maxPixel: 1400) }).value else { failed = true; Haptics.play(.warning); return }
                var photo = StoredPhoto()
                photo.jpeg = jpeg
                if let image = UIImage(data: jpeg) { PhotoTool.cache.setObject(image, forKey: photo.id as NSUUID) }
                draft = photo
                photoID = photo.id
                focus = 0.5
                Haptics.play(.success)
            }
        }
        if failed { Text("Dieses Bild konnte nicht gelesen werden.").font(.footnote).foregroundStyle(.orange) }
        if photoID != nil {
            LabeledContent("Ausschnitt") { Slider(value: $focus, in: 0...1) { Text("Ausschnitt") } minimumValueLabel: { Image(systemName: "arrow.up") } maximumValueLabel: { Image(systemName: "arrow.down") }.frame(maxWidth: 220) }
            Button("Bild entfernen", systemImage: "trash", role: .destructive) { photoID = nil; draft = nil }
        }
    }
}
