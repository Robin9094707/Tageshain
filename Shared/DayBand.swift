import SwiftUI
import TageshainCore

/// Ein Tag als Himmelsstreifen mit farbigen Einträgen, für Übersicht und Widgets.
struct DayBand: View {
    /// Beginn und Dauer in Minuten.
    let segments: [(start: Int, minutes: Int, color: Color)]
    var now: Int?

    init(segments: [(Int, Int, Color)], now: Int? = nil) {
        self.segments = segments.map { (start: $0.0, minutes: $0.1, color: $0.2) }
        self.now = now
    }

    var body: some View {
        Canvas { context, size in
            let sky = Gradient(stops: stride(from: 0.0, through: 24, by: 1).map { .init(color: Sky.colors($0)[1], location: $0 / 24) })
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
            for s in segments {
                let x = size.width * Double(s.start) / 1440
                let w = max(size.width * Double(min(s.minutes, 1440 - s.start)) / 1440, 5)
                let box = Path(roundedRect: CGRect(x: x, y: size.height * 0.2, width: w, height: size.height * 0.6), cornerRadius: min(w, size.height * 0.6) / 2.4)
                context.fill(box, with: .color(s.color))
                context.stroke(box, with: .color(.white.opacity(0.7)), lineWidth: 1)
            }
            if let now {
                let x = size.width * Double(now) / 1440
                context.fill(Path(roundedRect: CGRect(x: x - 1.25, y: 0, width: 2.5, height: size.height), cornerRadius: 1.25), with: .color(.red))
            }
        }.clipShape(.rect(cornerRadius: 9, style: .continuous)).accessibilityHidden(true)
    }
}
