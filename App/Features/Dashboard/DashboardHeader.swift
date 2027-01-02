import SwiftUI
import TageshainCore

/// Kopf der Startseite: Landschaft zur Uhrzeit, eigenes Bild oder schlichter Text.
struct DashboardHeader: View {
    static var shade: LinearGradient { LinearGradient(colors: [.black.opacity(0.4), .black.opacity(0.08), .black.opacity(0.4)], startPoint: .top, endPoint: .bottom) }
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        let style = model.settings.header
        if style != .none {
            TimelineView(.everyMinute) { context in
                Button { Haptics.play(.tap); model.router.openTimeline(on: model.today, minute: TimeOfDay(.now).minutes) } label: { content(style, now: context.date) }
                    .buttonStyle(.plain).accessibilityHint("Öffnet die Zeitleiste")
            }
        }
    }

    @ViewBuilder
    private func content(_ style: AppSettings.HeaderStyle, now: Date) -> some View {
        let hour = model.router.previewHour ?? Sky.hour(of: now)
        let photo = style == .photo ? model.photo(model.settings.headerPhotoID) : nil
        if style == .plain {
            text(now, hour).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6).contentShape(.rect).accessibilityElement(children: .combine)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                text(now, hour)
                Spacer(minLength: photo == nil ? 70 : 50)
                next(now, onPhoto: photo != nil, hour: hour)
            }
            .foregroundStyle(photo == nil ? Sky.text(hour) : .white)
            .shadow(color: .black.opacity(photo != nil ? 0.45 : 0), radius: 5, y: 1)
            .padding(18).frame(maxWidth: .infinity, minHeight: 206, alignment: .topLeading)
            .background {
                if let photo {
                    FocusedPhoto(image: photo, crop: model.settings.headerCrop).overlay { Self.shade }
                } else { Landscape(hour: hour, accent: theme.accent(at: hour), hills: 0.38, travels: true).overlay { LivingSky(hour: hour) } }
            }
            .clipShape(.rect(cornerRadius: 28, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 16, y: 8)
            .accessibilityElement(children: .combine)
        }
    }

    private func text(_ now: Date, _ hour: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: model.greeting(at: now)).font(.title.bold())
            Text(verbatim: GermanText.long(model.today)).font(.subheadline.weight(.medium)).opacity(0.85)
            if let holiday = model.workCalendar.holiday(on: model.today) { Label(holiday.name, systemImage: "star.fill").font(.subheadline.weight(.medium)).opacity(0.85) }
        }.multilineTextAlignment(.leading)
    }

    @ViewBuilder
    private func next(_ now: Date, onPhoto: Bool, hour: Double) -> some View {
        let minute = TimeOfDay(now).minutes
        if model.settings.headerShowsNext, !model.settings.dashboard.contains(.timeline), let item = model.timeline(on: model.today).first(where: { ($0.start ?? -1) >= minute && !$0.isDone }) {
            HStack(spacing: 8) {
                Image(systemName: item.symbol).font(.footnote.weight(.bold))
                Text(verbatim: "\(TimeOfDay(minutes: item.start ?? 0).text)  \(item.title)").font(.subheadline.weight(.semibold)).lineLimit(1)
            }
            .foregroundStyle(.white).shadow(radius: 0)
            .padding(.horizontal, 13).padding(.vertical, 9)
            .background(.black.opacity(0.34), in: .capsule)
            .accessibilityLabel("Als Nächstes: \(item.title), \(TimeOfDay(minutes: item.start ?? 0).text) Uhr")
        }
    }
}

extension AppModel {
    func greeting(at now: Date) -> String {
        let name = settings.nickname.isEmpty ? "" : ", \(settings.nickname)"
        let day = today
        if settings.easterEggs, day.month == 1, day.day == 1 { return "Frohes neues Jahr\(name)" }
        if let b = settings.birthday, b.month == day.month, b.day == day.day { return "Alles Gute zum Geburtstag\(name)" }
        switch TimeOfDay(now).hour {
        case 5..<11: return "Guten Morgen\(name)"
        case 11..<17: return "Guten Tag\(name)"
        case 17..<23: return "Guten Abend\(name)"
        default: return "Gute Nacht\(name)"
        }
    }
}
