import AppIntents
import SwiftUI
import TageshainCore
import WidgetKit

// MARK: Auswahl in „Widget bearbeiten“

struct DesignEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Entwurf"
    static let defaultQuery = DesignQuery()
    let id: UUID
    let name: String
    let detail: String
    let symbol: String
    init(_ d: WidgetDesign) {
        id = d.id
        name = d.name
        detail = "\(d.content.title) · \(d.background.title)"
        symbol = d.content.symbol
    }
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)", subtitle: "\(detail)", image: .init(systemName: symbol)) }
}

struct DesignQuery: EntityQuery {
    private var own: [DesignEntity] { SharedSnapshot.load().designs.map(DesignEntity.init) }
    /// Vorlagen ohne eigenes Bild; so ist auch ohne eigenen Entwurf sofort etwas wählbar.
    private var templates: [DesignEntity] { WidgetDesign.templates.filter { $0.background != .photo }.map(DesignEntity.init) }
    func entities(for identifiers: [UUID]) async throws -> [DesignEntity] { (own + templates).filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> IntentItemCollection<DesignEntity> {
        var sections: [IntentItemSection<DesignEntity>] = []
        if !own.isEmpty { sections.append(IntentItemSection("Deine Entwürfe", items: own.map { IntentItem($0) })) }
        sections.append(IntentItemSection("Vorlagen", items: templates.map { IntentItem($0) }))
        return IntentItemCollection(sections: sections)
    }
    func defaultResult() async -> DesignEntity? { own.first }
}

struct ChooseDesignIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Entwurf wählen"
    static let description = IntentDescription("Zeigt einen Entwurf aus der Widget-Werkstatt.")
    @Parameter(title: "Entwurf") var design: DesignEntity?
}

struct CountdownEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Countdown"
    static let defaultQuery = CountdownQuery()
    let id: UUID
    let name: String
    let detail: String
    let symbol: String
    init(_ c: Countdown) {
        id = c.id
        name = c.title
        detail = c.next(from: Day(.now)).map { "\(GermanText.dayMonth($0)) \($0.year)" } ?? "Vorbei"
        symbol = c.symbol
    }
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)", subtitle: "\(detail)", image: .init(systemName: symbol)) }
}

struct CountdownQuery: EntityQuery {
    private var all: [CountdownEntity] { SharedSnapshot.load().countdowns.map(CountdownEntity.init) }
    func entities(for identifiers: [UUID]) async throws -> [CountdownEntity] { all.filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> [CountdownEntity] { all }
}

struct ChooseCountdownIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Countdown wählen"
    static let description = IntentDescription("Ohne Auswahl erscheint immer der nächste Countdown.")
    @Parameter(title: "Countdown") var countdown: CountdownEntity?
}

// MARK: Zeitpunkte

struct FaceEntry: TimelineEntry {
    let date: Date
    let snapshot: SharedSnapshot
    var id: UUID?
}

enum FaceTimes {
    /// Volle Stunden bis zum nächsten Tag. Mit Bild nur wenige Einträge, weil Widgets wenig Speicher haben.
    static func dates(from now: Date, hours: Int, extra: [Date] = []) -> [Date] {
        let midnight = Day(now).adding(1).date()
        let full = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 3600).rounded(.down) * 3600)
        let ticks = hours > 0 ? (1...hours).map { full.addingTimeInterval(Double($0) * 3600) } : []
        return Array(Set([now, midnight] + ticks + extra.filter { $0 > now }.prefix(8).map { $0.addingTimeInterval(1) })).sorted()
    }
}

struct HourlyProvider: TimelineProvider {
    func placeholder(in context: Context) -> FaceEntry { FaceEntry(date: .now, snapshot: SharedSnapshot()) }
    func getSnapshot(in context: Context, completion: @escaping (FaceEntry) -> Void) { completion(FaceEntry(date: .now, snapshot: .load())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<FaceEntry>) -> Void) {
        let s = SharedSnapshot.load()
        completion(Timeline(entries: FaceTimes.dates(from: .now, hours: 24).map { FaceEntry(date: $0, snapshot: s) }, policy: .atEnd))
    }
}

struct DesignProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> FaceEntry { FaceEntry(date: .now, snapshot: SharedSnapshot()) }
    func snapshot(for configuration: ChooseDesignIntent, in context: Context) async -> FaceEntry { FaceEntry(date: .now, snapshot: .load(), id: configuration.design?.id) }
    func timeline(for configuration: ChooseDesignIntent, in context: Context) async -> Timeline<FaceEntry> {
        let s = SharedSnapshot.load()
        let design = s.design(configuration.design?.id)
        let changes = (s.events + s.alarms).compactMap(\.date).filter { $0 < Day(.now).adding(1).date() }.sorted()
        let hours = design?.background == .photo ? (design?.content == .countdown ? 6 : 0) : 24
        return Timeline(entries: FaceTimes.dates(from: .now, hours: hours, extra: design?.background == .photo ? Array(changes.prefix(2)) : changes).map { FaceEntry(date: $0, snapshot: s, id: configuration.design?.id) }, policy: .atEnd)
    }
}

struct CountdownProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> FaceEntry { FaceEntry(date: .now, snapshot: SharedSnapshot()) }
    func snapshot(for configuration: ChooseCountdownIntent, in context: Context) async -> FaceEntry { FaceEntry(date: .now, snapshot: .load(), id: configuration.countdown?.id) }
    func timeline(for configuration: ChooseCountdownIntent, in context: Context) async -> Timeline<FaceEntry> {
        let s = SharedSnapshot.load()
        let c = s.countdown(configuration.countdown?.id, at: .now)
        let needsHours = c.map { $0.unit == .hours || $0.time != nil } ?? false
        return Timeline(entries: FaceTimes.dates(from: .now, hours: needsHours ? (c?.photoID == nil ? 24 : 6) : 0).map { FaceEntry(date: $0, snapshot: s, id: configuration.countdown?.id) }, policy: .atEnd)
    }
}

extension SharedSnapshot {
    func design(_ id: UUID?) -> WidgetDesign? { (designs + WidgetDesign.templates).first { $0.id == id } ?? designs.first }
}

private extension View {
    func link(_ path: String) -> some View { widgetURL(URL(string: "tageshain://\(path)")).environment(\.locale, Locale(identifier: "de_DE")) }
}

private extension WidgetFamily {
    var size: WidgetSize { switch self { case .systemMedium: .medium; case .systemLarge: .large; default: .small } }
}

// MARK: Mein Widget

struct CustomWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "custom", intent: ChooseDesignIntent.self, provider: DesignProvider()) { CustomWidgetView(entry: $0) }
            .configurationDisplayName("Mein Widget").description("Dein eigener Entwurf aus der Widget-Werkstatt.").supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

private struct CustomWidgetView: View {
    let entry: FaceEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let shape = family.lockShape {
            let d = entry.snapshot.design(entry.id)
            LockFace(content: d.map { LockContent($0.content) } ?? .dayClock, snapshot: entry.snapshot, date: entry.date, shape: shape, countdownID: d?.countdownID, text: d?.text ?? "")
                .containerBackground(.clear, for: .widget).link(d.map(target) ?? "studio")
        } else if let d = entry.snapshot.design(entry.id) {
            DesignForeground(design: d, snapshot: entry.snapshot, date: entry.date, size: family.size)
                .containerBackground(for: .widget) { DesignBackground(design: d, photo: d.background == .photo ? SharedSnapshot.photo(d.photoID) : nil, date: entry.date) }
                .link(target(d))
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "paintbrush.pointed.fill").font(.title2)
                Spacer(minLength: 0)
                Text("Gestalte dein Widget").font(.headline)
                Text("Tippe hier und öffne die Widget-Werkstatt.").font(.caption)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).foregroundStyle(.white)
                .containerBackground(Color(hex: entry.snapshot.accentHex).gradient, for: .widget).link("studio")
        }
    }

    private func target(_ d: WidgetDesign) -> String {
        switch d.content {
        case .countdown: entry.snapshot.countdown(d.countdownID, at: entry.date).map { "countdown/\($0.id)" } ?? "countdowns"
        case .date, .nextEvent: "planner"
        case .tasks: "reminders"
        case .commitments: "commitments"
        case .alarm: "alarms"
        case .grove, .text, .photo: "today"
        }
    }
}

// MARK: Countdown

struct CountdownWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "countdown", intent: ChooseCountdownIntent.self, provider: CountdownProvider()) { CountdownWidgetView(entry: $0) }
            .configurationDisplayName("Countdown").description("Dein schöner Tag, auf Wunsch mit eigenem Bild.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

private struct CountdownWidgetView: View {
    let entry: FaceEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let c = entry.snapshot.countdown(entry.id, at: entry.date) {
            content(c).link("countdown/\(c.id)")
        } else {
            Label("Noch kein Countdown", systemImage: "gift.fill").font(.subheadline).containerBackground(.background, for: .widget).link("countdowns")
        }
    }

    @ViewBuilder
    private func content(_ c: Countdown) -> some View {
        switch family {
        case .accessoryInline, .accessoryCircular, .accessoryRectangular:
            LockFace(content: .countdown, snapshot: entry.snapshot, date: entry.date, shape: family.lockShape ?? .circular, countdownID: c.id).containerBackground(.clear, for: .widget)
        default:
            CountdownForeground(countdown: c, date: entry.date, isWide: family != .systemSmall)
                .containerBackground(for: .widget) { CountdownBackground(countdown: c, photo: SharedSnapshot.photo(c.photoID)) }
        }
    }
}

// MARK: Dranbleiben

struct CommitmentWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "commitments", provider: HourlyProvider()) { CommitmentWidgetView(entry: $0) }
            .configurationDisplayName("Dranbleiben").description("Deine Vorhaben für heute, direkt zum Bestätigen.").supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

private struct CommitmentWidgetView: View {
    let entry: FaceEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let items = entry.snapshot.commitments(on: Day(entry.date))
        let done = items.filter(\.isDone).count
        let accent = Color(hex: entry.snapshot.accentHex)
        Group {
            if let shape = family.lockShape {
                LockFace(content: .commitments, snapshot: entry.snapshot, date: entry.date, shape: shape)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("Dranbleiben", systemImage: "checkmark.seal.fill").font(.caption.weight(.semibold)).foregroundStyle(accent).lineLimit(1)
                        Spacer(minLength: 0)
                        if family == .systemMedium, !items.isEmpty { Text(verbatim: "\(done) von \(items.count)").font(.caption).foregroundStyle(.secondary) }
                    }
                    if items.isEmpty { Text("Heute steht nichts an.").font(.subheadline).foregroundStyle(.secondary) }
                    ForEach(items.sorted { !$0.isDone && $1.isDone }.prefix(3)) { row($0) }
                    Spacer(minLength: 0)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }.containerBackground(.background, for: .widget).link("commitments")
    }

    @ViewBuilder
    private func row(_ item: SharedSnapshot.CommitmentState) -> some View {
        let label = HStack(spacing: 8) {
            Image(systemName: item.isDone ? "checkmark.circle.fill" : item.needsApp ? "arrow.up.forward.circle" : "circle").font(.title3).foregroundStyle(Color(hex: item.colorHex))
            Text(verbatim: item.title).font(.subheadline.weight(.medium)).strikethrough(item.isDone).foregroundStyle(item.isDone ? .secondary : .primary).lineLimit(1)
            Spacer(minLength: 0)
            if family == .systemMedium { Text(verbatim: item.time.text).font(.caption).foregroundStyle(.secondary) }
        }
        // Nur einfache Bestätigungen gehen direkt; alles andere öffnet die App. Der Vorgriff auf morgen ist gesperrt.
        if item.isDone || Day(entry.date) != Day(.now) { label } else if item.needsApp {
            Link(destination: URL(string: "tageshain://commitment/\(item.id)")!) { label }
        } else {
            Button(intent: ConfirmCommitmentWidgetIntent(sourceID: item.id.uuidString)) { label }.buttonStyle(.plain).accessibilityLabel("\(item.title) bestätigen")
        }
    }
}

// MARK: Hain, Landschaft und Zeitleiste

struct GroveWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "grove", provider: HourlyProvider()) { entry in
            let counts = entry.snapshot.grove(on: Day(entry.date))
            let accent = Color(hex: entry.snapshot.accentHex)
            VStack(alignment: .leading, spacing: 2) {
                Text("Mein Hain").font(.headline)
                Text(verbatim: counts.reduce(0, +) == 0 ? "Hier wächst bald etwas" : "\(counts.reduce(0, +)) erledigt").font(.caption).foregroundStyle(.secondary)
                GroveCanvas(counts: counts, accent: accent)
            }.frame(maxWidth: .infinity, alignment: .leading)
                .containerBackground(for: .widget) { LinearGradient(colors: [accent.opacity(0.08), accent.opacity(0.28)], startPoint: .top, endPoint: .bottom).background(.background) }
                .link("today")
        }.configurationDisplayName("Mein Hain").description("Was diese Woche gewachsen ist.").supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct SkyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "sky", provider: HourlyProvider()) { SkyWidgetView(entry: $0) }
            .configurationDisplayName("Tageslandschaft").description("Himmel und Hügel wandeln sich mit der Tageszeit.").supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

private struct SkyWidgetView: View {
    let entry: FaceEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        let day = Day(entry.date), hour = Sky.hour(of: entry.date), minute = TimeOfDay(entry.date).minutes
        let next = entry.snapshot.plan(on: day)?.entries.first { ($0.start ?? -1) >= minute && !$0.isDone }
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: GermanText.weekday(day.weekday)).font(.subheadline.weight(.semibold)).opacity(0.9)
            Text(verbatim: family == .systemSmall ? "\(day.day). \(GermanText.months[day.month - 1].prefix(3))" : GermanText.dayMonth(day)).font(.system(size: family == .systemLarge ? 44 : 30, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
            if let next { Text(verbatim: "\(TimeOfDay(minutes: next.start ?? 0).text) \(next.title)").font(.caption.weight(.medium)).lineLimit(1) }
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(Sky.text(hour))
            .containerBackground(for: .widget) { Landscape(hour: hour, accent: Color(hex: entry.snapshot.accentHex), orbAt: family == .systemSmall ? UnitPoint(x: 0.76, y: 0.86) : nil) }
            .link("today")
    }
}

struct TimelineWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "timeline", provider: HourlyProvider()) { TimelineWidgetView(entry: $0) }
            .configurationDisplayName("Zeitleiste").description("Dein Tag von Mitternacht bis Mitternacht.").supportedFamilies([.systemMedium, .systemLarge])
    }
}

private struct TimelineWidgetView: View {
    let entry: FaceEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        let day = Day(entry.date), minute = TimeOfDay(entry.date).minutes
        let entries = entry.snapshot.plan(on: day)?.entries ?? []
        let coming = entries.filter { e in e.start.map { $0 + e.minutes > minute } ?? !e.isDone }
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label("Zeitleiste", systemImage: "clock").font(.caption.weight(.semibold)).foregroundStyle(Color(hex: entry.snapshot.accentHex))
                Spacer()
                Text(verbatim: "\(GermanText.weekday(day.weekday)), \(GermanText.dayMonth(day))").font(.caption).foregroundStyle(.secondary)
            }
            DayBand(segments: entries.compactMap { e in e.start.map { ($0, e.minutes, Color(hex: e.colorHex)) } }, now: minute).frame(height: 30)
            if coming.isEmpty { Text("Der Rest des Tages ist frei.").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(coming.prefix(family == .systemLarge ? 8 : 2)) { e in
                HStack(spacing: 8) {
                    Image(systemName: e.symbol).font(.caption2.weight(.bold)).foregroundStyle(.white).frame(width: 22, height: 22).background(Color(hex: e.colorHex), in: .circle)
                    Text(verbatim: e.title).font(.subheadline.weight(.medium)).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(verbatim: e.start.map { TimeOfDay(minutes: $0).text } ?? "Ganztägig").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }.containerBackground(.background, for: .widget).link("planner")
    }
}

struct MoreWidgetsBundle: WidgetBundle {
    var body: some Widget {
        CustomWidget()
        CountdownWidget()
        CommitmentWidget()
        GroveWidget()
        SkyWidget()
        TimelineWidget()
    }
}
