import SwiftUI
import TageshainCore

/// Zeigt die Vorschau einer Mitteilung, auch über einem geöffneten Editor. Dessen Eingaben bleiben erhalten.
struct PreviewHost: ViewModifier {
    let isActive: Bool
    var isNested = false
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content.sheet(item: Binding(get: { isActive ? model.router.preview : nil }, set: { if $0 == nil { model.router.preview = nil } }), onDismiss: {
            guard let target = model.router.contentAfterPreview else { return }
            model.router.contentAfterPreview = nil
            model.openContent(target)
        }) { target in
            Group {
                if target.kind == .commitment { CommitmentConfirmView(commitmentID: target.id, day: target.day) } else { ContentPreview(target: target, canOpen: !isNested) }
            }
            .environment(\.theme, theme).tint(theme.accent).preferredColorScheme(theme.colorScheme)
        }
    }
}

/// Knöpfe nebeneinander; bei großer Schrift untereinander, damit nichts abgeschnitten wird.
struct AdaptiveRow<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { content }
            VStack(spacing: 10) { content }
        }
    }
}

/// Vorschau eines Eintrags mit den naheliegenden Aktionen.
struct ContentPreview: View {
    let target: ContentTarget
    let canOpen: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var appeared = false

    private struct Info {
        var kind = ""
        var title = ""
        var symbol = "bell.fill"
        var color = Color.accentColor
        var rows: [(String, String)] = []
        var photo: UIImage?
    }

    var body: some View {
        let info = info
        ScrollView {
            VStack(spacing: 18) {
                hero(info)
                if !info.rows.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(info.rows, id: \.1) { symbol, text in
                            Label { Text(verbatim: text).frame(maxWidth: .infinity, alignment: .leading) } icon: { Image(systemName: symbol).foregroundStyle(info.color) }
                        }
                    }.card()
                }
                VStack(spacing: 10) { actions }.controlSize(.large)
            }.padding()
        }
        .scrollBounceBehavior(.basedOnSize)
        .themedBackground()
        .presentationDetents([.medium, .large]).presentationDragIndicator(.visible).presentationCornerRadius(34)
        .onAppear { withAnimation(theme.animatesDecoration ? .spring(duration: 0.6, bounce: 0.35) : nil) { appeared = true } }
        .accessibilityIdentifier("preview")
    }

    private func hero(_ info: Info) -> some View {
        HStack(spacing: 16) {
            Image(systemName: info.symbol).font(.title.weight(.semibold)).frame(width: 64, height: 64).background(.white.opacity(0.22), in: .circle)
                .scaleEffect(appeared ? 1 : 0.5).symbolEffect(.bounce, value: appeared).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: info.kind).font(.subheadline.weight(.semibold)).opacity(0.85)
                Text(verbatim: info.title).font(.title2.bold())
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white).padding(20).frame(maxWidth: .infinity, minHeight: 110, alignment: .bottomLeading)
        .background {
            if let photo = info.photo { FocusedPhoto(image: photo, crop: PhotoCrop()).overlay(.black.opacity(0.4)) } else {
                LinearGradient(colors: [info.color, info.color.mix(with: .black, by: 0.35)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
        .clipShape(.rect(cornerRadius: 28, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var info: Info {
        var i = Info()
        i.color = theme.accent
        i.kind = target.kind.title
        switch target.kind {
        case .reminder:
            guard let r = model.reminders.first(where: { $0.id == target.id }) else { break }
            i.kind = "Erinnerung"; i.title = r.title; i.symbol = r.symbol; i.color = model.color(for: r)
            if let day = r.dueDay { i.rows.append(("clock", GermanText.relative(day, today: model.today) + (r.dueTime.map { ", \($0.text) Uhr" } ?? ""))) }
            if !r.details.isEmpty { i.rows.append(("text.alignleft", r.details)) }
            if !r.notes.isEmpty { i.rows.append(("note.text", r.notes)) }
            if !r.subtasks.isEmpty { i.rows.append(("checklist", "\(r.subtasks.filter(\.isDone).count) von \(r.subtasks.count) Unteraufgaben")) }
        case .event, .household:
            guard let e = model.events.first(where: { $0.id == target.id }) else { break }
            i.kind = e.style.title; i.title = e.title; i.symbol = e.symbol; i.color = model.color(for: e)
            i.rows.append(("clock", "\(GermanText.relative(model.eventDay(target), today: model.today)), \(e.timeText)"))
            if !e.location.isEmpty { i.rows.append(("mappin", e.location)) }
            if !e.notes.isEmpty { i.rows.append(("note.text", e.notes)) }
        case .routine:
            guard let r = model.routines.first(where: { $0.id == target.id }) else { break }
            i.kind = "Routine"; i.title = r.name; i.symbol = r.symbol; i.color = Color(hex: r.colorHex)
            i.rows.append(("clock", "\(r.steps.count) Schritte, etwa \(GermanText.duration(minutes: r.totalMinutes))"))
        case .therapy, .therapySegment:
            i.symbol = "person.2.fill"; i.kind = "Termin"; i.title = "Geschützter Bereich"
            guard !model.settings.locksTherapy || model.lock.isTherapyUnlocked, !model.settings.discreetTherapy, let s = model.sessions.first(where: { $0.id == target.id }) else { break }
            i.title = s.title; i.rows.append(("clock", s.timeText))
        case .timer:
            guard let t = model.timers.first(where: { $0.id == target.id }) else { break }
            i.kind = "Timer"; i.title = t.name; i.symbol = t.symbol; i.color = Color(hex: t.colorHex)
        case .shopping:
            guard let l = model.shoppingLists.first(where: { $0.id == target.id }) else { break }
            i.kind = "Einkaufsliste"; i.title = l.name; i.symbol = "cart.fill"; i.color = Color(hex: l.colorHex)
            i.rows.append(("cart", "\(l.openItems.count) offen"))
        case .location:
            guard let r = model.locationRules.first(where: { $0.id == target.id }) else { break }
            i.kind = "Ort"; i.symbol = "mappin.and.ellipse"; i.title = r.message.isEmpty ? "Erinnerung am Ort" : r.message
            if let p = model.places.first(where: { $0.id == r.placeID }) { i.rows.append((p.symbol, "\(r.event.title): \(p.name)")) }
            if let l = model.shoppingLists.first(where: { $0.id == r.shoppingListID }) { i.rows.append(("cart", "\(l.name): \(l.openItems.count) offen")) }
        case .countdown:
            guard let c = model.countdowns.first(where: { $0.id == target.id }) else { break }
            i.kind = "Vorfreude"; i.title = c.title; i.symbol = c.symbol; i.color = Color(hex: c.colorHex); i.photo = model.photo(c.photoID)
            if let face = c.display(now: .now) { i.rows.append(("gift", face.value == "0" ? face.label : "Noch \(face.value) \(face.label)")) }
        case .departure:
            guard let d = model.departures.first(where: { $0.id == target.id }) else { break }
            i.kind = "Losgehen"; i.title = d.title; i.symbol = d.symbol; i.color = Color(hex: d.colorHex)
            i.rows.append(("figure.walk", "Losgehen um \(TimeOfDay(d.leaveDate(on: target.day)).text) Uhr"))
            i.rows.append(("mappin", "Ankommen um \(d.arrival.text) Uhr"))
        case .commitment: break
        }
        return i
    }

    @ViewBuilder
    private var actions: some View {
        switch target.kind {
        case .reminder:
            if let r = model.reminders.first(where: { $0.id == target.id }), r.isActive {
                primary("Erledigen", "checkmark") { model.complete(r) }
                AdaptiveRow {
                    secondary("In 15 Min.", "clock") { model.snooze(r, minutes: 15) }
                    secondary("Morgen", "sunrise") { model.moveToTomorrow([r]) }
                }
            }
        case .event, .household:
            if let e = model.events.first(where: { $0.id == target.id }), !e.completedDays.contains(model.eventDay(target)) {
                primary("Erledigt", "checkmark") { var copy = e; copy.completedDays.insert(model.eventDay(target)); model.save(copy); Haptics.play(.success) }
            }
        case .routine:
            if let r = model.routines.first(where: { $0.id == target.id }), !r.steps.isEmpty, canOpen {
                primary(r.run == nil ? "Jetzt starten" : "Fortsetzen", "play.fill", dismisses: false) { model.startRoutine(r.id); Haptics.play(.toggle); open() }
            }
        case .therapy, .therapySegment, .timer, .shopping, .location, .countdown, .commitment, .departure: EmptyView()
        }
        if canOpen, target.kind != .routine { secondary("Öffnen", "arrow.up.forward.app") { model.router.contentAfterPreview = target } }
        if canOpen, target.kind == .routine { secondary("Bearbeiten", "pencil") { if let r = model.routines.first(where: { $0.id == target.id }) { Task { try? await Task.sleep(for: .seconds(0.6)); if model.router.sheet == nil { model.router.sheet = .routine(r) } } } } }
    }

    private func open() { model.router.contentAfterPreview = target; dismiss() }

    private func primary(_ title: LocalizedStringKey, _ symbol: String, dismisses: Bool = true, _ action: @escaping () -> Void) -> some View {
        Button { action(); if dismisses { dismiss() } } label: { Label(title, systemImage: symbol).fontWeight(.semibold).frame(maxWidth: .infinity) }.buttonStyle(.glassProminent)
    }

    private func secondary(_ title: LocalizedStringKey, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button { action(); Haptics.play(.tap); dismiss() } label: { Label(title, systemImage: symbol).lineLimit(1).frame(maxWidth: .infinity) }.buttonStyle(.glass)
    }
}
