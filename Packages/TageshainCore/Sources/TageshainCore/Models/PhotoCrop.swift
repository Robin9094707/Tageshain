#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// Bildausschnitt, unabhängig von der Größe der Fläche. So passt derselbe Ausschnitt in kleine und breite Widgets.
public struct PhotoCrop: Hashable, Sendable {
    /// 0 = linker bzw. oberer Rand, 1 = rechter bzw. unterer Rand.
    public var x: Double
    public var y: Double
    public var zoom: Double
    public static let zoomRange = 1.0...4.0

    public init(x: Double? = nil, y: Double = 0.5, zoom: Double? = nil) {
        self.x = min(max(x ?? 0.5, 0), 1)
        self.y = min(max(y, 0), 1)
        self.zoom = min(max(zoom ?? 1, Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
    }

    /// Lage des Bildes in einer Fläche: gefüllt, vergrößert und verschoben, immer ohne leeren Rand.
    public func layout(image: CGSize, in area: CGSize) -> CGRect {
        let wide = Double(area.width) / max(Double(image.width), 1)
        let high = Double(area.height) / max(Double(image.height), 1)
        let scale = max(wide, high) * zoom
        let w = Double(image.width) * scale, h = Double(image.height) * scale
        return CGRect(x: (Double(area.width) - w) * x, y: (Double(area.height) - h) * y, width: w, height: h)
    }

    /// Verschiebt das Bild um die Strecke des Fingers.
    public func moved(dx: Double, dy: Double, image: CGSize, in area: CGSize) -> PhotoCrop {
        let r = layout(image: image, in: area)
        let slackX = area.width - r.width, slackY = area.height - r.height
        return PhotoCrop(x: abs(slackX) < 0.5 ? x : x + dx / slackX, y: abs(slackY) < 0.5 ? y : y + dy / slackY, zoom: zoom)
    }

    /// Vergrößert um die Mitte des Ausschnitts, damit das Motiv an seinem Platz bleibt.
    public func zoomed(to value: Double, image: CGSize, in area: CGSize) -> PhotoCrop {
        let old = layout(image: image, in: area)
        var new = PhotoCrop(x: x, y: y, zoom: value)
        let r = new.layout(image: image, in: area)
        func focus(_ length: Double, _ oldOrigin: Double, _ oldSize: Double, _ newSize: Double, _ keep: Double) -> Double {
            let slack = length - newSize
            guard abs(slack) >= 0.5, oldSize > 0 else { return keep }
            return (length / 2 - (length / 2 - oldOrigin) / oldSize * newSize) / slack
        }
        new = PhotoCrop(x: focus(area.width, old.minX, old.width, r.width, x), y: focus(area.height, old.minY, old.height, r.height, y), zoom: value)
        return new
    }
}

public extension WidgetDesign {
    var crop: PhotoCrop {
        get { PhotoCrop(x: photoFocusX, y: photoFocus, zoom: photoZoom) }
        set { photoFocusX = newValue.x; photoFocus = newValue.y; photoZoom = newValue.zoom }
    }
}
public extension Countdown {
    var crop: PhotoCrop {
        get { PhotoCrop(x: photoFocusX, y: photoFocus, zoom: photoZoom) }
        set { photoFocusX = newValue.x; photoFocus = newValue.y; photoZoom = newValue.zoom }
    }
}
public extension StoredThing {
    var crop: PhotoCrop {
        get { PhotoCrop(x: photoFocusX, y: photoFocus, zoom: photoZoom) }
        set { photoFocusX = newValue.x; photoFocus = newValue.y; photoZoom = newValue.zoom }
    }
}
public extension AppSettings {
    var headerCrop: PhotoCrop {
        get { PhotoCrop(x: headerPhotoFocusX, y: headerPhotoFocus, zoom: headerPhotoZoom) }
        set { headerPhotoFocusX = newValue.x; headerPhotoFocus = newValue.y; headerPhotoZoom = newValue.zoom }
    }
}
