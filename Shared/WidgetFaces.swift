import SwiftUI
import TageshainCore
import WidgetKit

enum WidgetSize: String, CaseIterable {
    case small, medium, large
    var title: String { ["Klein", "Mittel", "Groß"][Self.allCases.firstIndex(of: self)!] }
    /// Maße wie auf einem aktuellen iPhone.
    var points: CGSize { [CGSize(width: 170, height: 170), CGSize(width: 364, height: 170), CGSize(width: 364, height: 382)][Self.allCases.firstIndex(of: self)!] }
}

extension WidgetDesign.Lettering {
    var design: Font.Design { switch self { case .rounded: .rounded; case .standard: .default; case .serif: .serif; case .mono: .monospaced } }
}

/// Füllt die Fläche mit dem gewählten Bildausschnitt.
struct FocusedPhoto: View {
    let image: UIImage
    let crop: PhotoCrop
    var body: some View {
        GeometryReader { geo in
            let r = crop.layout(image: image.size, in: geo.size)
            if Self.isWidget, geo.size.width > 1, geo.size.height > 1 {
                Image(uiImage: cut(r, geo.size)).resizable().widgetAccentedRenderingMode(.fullColor)
            } else { Image(uiImage: image).resizable().widgetAccentedRenderingMode(.fullColor).frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY) }
        }.clipped().accessibilityHidden(true)
    }

    private static let isWidget = Bundle.main.bundlePath.hasSuffix(".appex")

    /// iOS verwirft Widgets mit zu großen Bildern. Deshalb kommt dort nur der sichtbare Teil in passender Größe an.
    private func cut(_ r: CGRect, _ size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = min(3, (900_000 / (size.width * size.height)).squareRoot())
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: r) }
    }
}

/// Abdunklung eines Bildes, damit die Schrift lesbar bleibt.
struct PhotoShade: View {
    let dim: Double
    var body: some View { LinearGradient(colors: [.black.opacity(dim * 0.5), .black.opacity(dim)], startPoint: .top, endPoint: .bottom) }
}

struct DesignBackground: View {
    let design: WidgetDesign
    let photo: UIImage?
    let date: Date

    var body: some View {
        let first = Color(hex: design.colorHex), second = Color(hex: design.secondHex)
        switch design.background {
        case .photo where photo != nil:
            FocusedPhoto(image: photo!, crop: design.crop).overlay { PhotoShade(dim: design.dim) }
        case .landscape: Landscape(hour: Sky.hour(of: date), accent: first, hills: 0.3)
        case .plain: Color(.secondarySystemGroupedBackground)
        case .gradient, .photo:
            LinearGradient(colors: [first, second], startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay { RadialGradient(colors: [.white.opacity(0.22), .clear], center: .topTrailing, startRadius: 0, endRadius: 240) }
        }
    }
}

struct DesignForeground: View {
    let design: WidgetDesign
    let snapshot: SharedSnapshot
    let date: Date
    let size: WidgetSize

    private var textColor: Color {
        switch design.background {
        case .landscape: Sky.text(Sky.hour(of: date))
        case .plain: .primary
        default: design.usesLightText ? .white : Color(hex: "#1D2A23")
        }
    }
    private var alignment: Alignment { switch design.position { case .top: .topLeading; case .center: .center; case .bottom: .bottomLeading } }
    private var isCentered: Bool { design.position == .center }

    var body: some View {
        content
            .fontDesign(design.lettering.design)
            .multilineTextAlignment(isCentered ? .center : .leading)
            .foregroundStyle(textColor)
            .shadow(color: .black.opacity(design.background == .photo && design.usesLightText ? 0.35 : 0), radius: 6, y: 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    }

    private func stack<C: View>(_ symbol: String?, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: isCentered ? .center : .leading, spacing: 3) {
            if design.showsSymbol, let symbol { Image(systemName: symbol).font(.title3.weight(.semibold)).padding(.bottom, 2).widgetAccentable() }
            content()
        }
    }

    private func big(_ text: String) -> some View { Text(verbatim: text).font(.system(size: size == .large ? 84 : 50, weight: .bold, design: design.lettering.design)).monospacedDigit().minimumScaleFactor(0.4).lineLimit(1).contentTransition(.numericText()) }

    private func empty(_ text: String, _ symbol: String) -> some View { stack(symbol) { Text(verbatim: text).font(.subheadline.weight(.medium)) } }

    @ViewBuilder
    private var content: some View {
        let today = Day(date)
        switch design.content {
        case .countdown:
            if let c = snapshot.countdown(design.countdownID, at: date), let face = c.display(now: date) {
                stack(c.symbol) {
                    big(face.value)
                    Text(verbatim: face.label).font(.subheadline.weight(.semibold)).opacity(0.9).lineLimit(1).minimumScaleFactor(0.7)
                    Text(verbatim: c.title).font(size == .large ? .title2.weight(.semibold) : .subheadline).lineLimit(size == .small ? 1 : 2)
                }
            } else { empty("Trage unter „Vorfreude“ einen Tag ein.", "gift.fill") }
        case .date:
            stack(nil) {
                Text(verbatim: GermanText.weekday(today.weekday)).font(size == .large ? .title.weight(.semibold) : .headline).lineLimit(1).minimumScaleFactor(0.7)
                big("\(today.day).")
                Text(verbatim: size == .small ? GermanText.months[today.month - 1] : "\(GermanText.months[today.month - 1]) \(String(today.year))").font(.subheadline.weight(.medium)).opacity(0.85)
            }
        case .nextEvent:
            if let e = snapshot.events.first(where: { $0.isAllDay ? $0.date.map { Day($0) >= today } ?? false : ($0.date ?? .distantPast) > date }) {
                stack(e.symbol) {
                    Text(verbatim: e.title).font(size == .large ? .largeTitle.bold() : .title3.bold()).lineLimit(size == .small ? 2 : 3).minimumScaleFactor(0.7)
                    Text(verbatim: when(e)).font(.subheadline.weight(.medium)).opacity(0.85)
                }
            } else { empty("Nichts geplant", "calendar") }
        case .tasks:
            lines(snapshot.openToday.map { (id: $0.id, title: $0.title, isDone: false) }, title: "Heute", symbol: "checklist", empty: "Für heute ist nichts offen")
        case .commitments:
            lines(snapshot.commitments(on: today).map { (id: $0.id, title: $0.title, isDone: $0.isDone) }, title: "Dranbleiben", symbol: "checkmark.seal.fill", empty: "Heute steht nichts an")
        case .alarm:
            if let a = snapshot.alarms.first(where: { ($0.date ?? .distantPast) > date }), let ring = a.date {
                stack("alarm.fill") {
                    big(TimeOfDay(ring).text)
                    Text(verbatim: "\(GermanText.relative(Day(ring), today: today)) · \(a.title)").font(.subheadline.weight(.medium)).lineLimit(1).opacity(0.85)
                }
            } else { empty("Kein Wecker aktiv", "alarm") }
        case .grove:
            VStack(alignment: .leading, spacing: 4) {
                Text("Mein Hain").font(.subheadline.weight(.semibold))
                GroveCanvas(counts: snapshot.grove(on: today), accent: design.background == .plain ? Color(hex: design.colorHex) : .white.mix(with: Color(hex: design.colorHex), by: 0.35))
            }
        case .text: stack(design.showsSymbol ? "quote.opening" : nil) { Text(verbatim: design.text.isEmpty ? "Dein Text" : design.text).font(size == .large ? .largeTitle.weight(.semibold) : size == .medium ? .title2.weight(.semibold) : .headline).minimumScaleFactor(0.5) }
        case .photo: Color.clear.accessibilityLabel(design.name)
        }
    }

    private func when(_ item: SharedSnapshot.Item) -> String {
        guard let start = item.date else { return "" }
        let day = GermanText.relative(Day(start), today: Day(date))
        return item.isAllDay ? day : "\(day), \(TimeOfDay(start).text)"
    }

    private func lines(_ items: [(id: UUID, title: String, isDone: Bool)], title: String, symbol: String, empty text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol).font(.subheadline.weight(.bold)).labelStyle(.titleAndIcon).widgetAccentable()
            if items.isEmpty { Text(verbatim: text).font(.subheadline).opacity(0.85) }
            ForEach(items.prefix(size == .large ? 8 : 3), id: \.id) { item in
                Label { Text(verbatim: item.title).strikethrough(item.isDone).lineLimit(1) } icon: { Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle") }.font(.subheadline).opacity(item.isDone ? 0.7 : 1)
            }
        }
    }
}

/// Vollständiges Widget für die Vorschau in der App.
struct DesignPreview: View {
    let design: WidgetDesign
    let snapshot: SharedSnapshot
    let photo: UIImage?
    var size: WidgetSize = .small
    var body: some View {
        DesignForeground(design: design, snapshot: snapshot, date: .now, size: size).padding(16)
            .background { DesignBackground(design: design, photo: photo, date: .now) }
            .frame(width: size.points.width, height: size.points.height)
            .clipShape(.rect(cornerRadius: 26, style: .continuous))
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityElement(children: .combine)
    }
}

/// Countdown als großes Bild- oder Farbfeld; Karte in der App und Fläche im Widget.
struct CountdownBackground: View {
    static var shade: LinearGradient { LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.62)], startPoint: .top, endPoint: .bottom) }
    let countdown: Countdown
    let photo: UIImage?
    var body: some View {
        let color = Color(hex: countdown.colorHex)
        if let photo {
            FocusedPhoto(image: photo, crop: countdown.crop).overlay { Self.shade }
        } else {
            LinearGradient(colors: [color.mix(with: .white, by: 0.12), color.mix(with: .black, by: 0.28)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay(alignment: .topTrailing) { Image(systemName: countdown.symbol).font(.system(size: 90)).foregroundStyle(.white.opacity(0.13)).rotationEffect(.degrees(-12)).offset(x: 18, y: -8) }
        }
    }
}

struct CountdownForeground: View {
    let countdown: Countdown
    let date: Date
    var isWide = false
    var body: some View {
        let today = Day(date)
        let face = countdown.display(now: date)
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 1) {
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if let face, face.value != "0" { Text(verbatim: face.value).font(.system(size: 52, weight: .bold, design: .rounded)).monospacedDigit().minimumScaleFactor(0.5).contentTransition(.numericText()) } else { Image(systemName: "party.popper.fill").font(.largeTitle) }
                    if isWide { Text(verbatim: face?.label ?? "Vorbei").font(.headline) }
                }
                if !isWide { Text(verbatim: face?.label ?? "Vorbei").font(.caption.weight(.semibold)).opacity(0.9) }
                Text(verbatim: countdown.title).font(isWide ? .title3.weight(.semibold) : .subheadline.weight(.semibold)).lineLimit(isWide ? 2 : 1)
                if isWide, let day = countdown.next(from: today) { Text(verbatim: "\(GermanText.weekday(day.weekday)), \(GermanText.dayMonth(day))" + (countdown.time.map { ", \($0.text) Uhr" } ?? "")).font(.footnote).opacity(0.85) }
            }
            if isWide {
                Spacer(minLength: 8)
                ZStack {
                    Circle().stroke(.white.opacity(0.25), lineWidth: 6)
                    Circle().trim(from: 0, to: countdown.progress(on: today)).stroke(.white, style: .init(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
                    Image(systemName: countdown.symbol).font(.headline)
                }.frame(width: 54, height: 54).accessibilityHidden(true)
            }
        }
        .foregroundStyle(.white).shadow(color: .black.opacity(0.3), radius: 5, y: 1).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }
}
