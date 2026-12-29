import AppIntents
import SwiftUI
import TageshainCore
import WidgetKit

struct SnapshotEntry: TimelineEntry { let date: Date; let snapshot: SharedSnapshot }

struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry { SnapshotEntry(date: .now, snapshot: SharedSnapshot()) }
    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) { completion(SnapshotEntry(date: .now, snapshot: .load())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let snapshot = SharedSnapshot.load()
        let now = Date.now
        // Nur zu echten Wechseln neu zeichnen: nach Terminen, Weckern und um Mitternacht.
        let midnight = Day(now).adding(1).date()
        let changes = (snapshot.alarms + snapshot.events + snapshot.upcomingReminders).compactMap(\.date).filter { $0 > now && $0 < midnight }
        let dates = [now] + Set(changes).sorted().prefix(12).map { $0.addingTimeInterval(1) }
        completion(Timeline(entries: dates.map { SnapshotEntry(date: $0, snapshot: snapshot) }, policy: .after(midnight)))
    }
}

private func when(_ item: SharedSnapshot.Item) -> String {
    guard let date = item.date else { return "" }
    let day = Day(date), today = Day(.now)
    let name = day == today ? "" : GermanText.relative(day, today: today)
    return [name, item.isAllDay ? "" : TimeOfDay(date).text].filter { !$0.isEmpty }.joined(separator: ", ")
}

private extension View {
    func widgetFrame(_ url: String) -> some View { widgetURL(URL(string: "tageshain://\(url)")).containerBackground(.background, for: .widget).environment(\.locale, Locale(identifier: "de_DE")) }
}

private struct Ring: View {
    let done: Int, total: Int, symbol: String, color: Color
    var body: some View {
        Gauge(value: Double(done), in: 0...Double(max(total, 1))) { Image(systemName: symbol) } currentValueLabel: { Text(verbatim: total == 0 ? "–" : "\(done)/\(total)") }
            .gaugeStyle(.accessoryCircularCapacity).tint(color).widgetAccentable()
    }
}

private struct ItemLines: View {
    let title: String, symbol: String, items: [SharedSnapshot.Item], accent: Color, empty: String
    @Environment(\.widgetFamily) private var family
    var body: some View {
        switch family {
        case .accessoryInline: Label(items.first.map { "\(when($0)) \($0.title)" } ?? empty, systemImage: symbol)
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Label(title, systemImage: symbol).font(.caption.weight(.semibold)).widgetAccentable()
                Text(verbatim: items.first?.title ?? empty).font(.headline).lineLimit(1)
                if let i = items.first { Text(verbatim: when(i)).font(.caption) }
            }.frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 8) {
                Label(title, systemImage: symbol).font(.caption.weight(.semibold)).foregroundStyle(accent)
                if items.isEmpty { Text(verbatim: empty).font(.subheadline).foregroundStyle(.secondary) }
                ForEach(items.prefix(family == .systemSmall ? 2 : 3)) { i in
                    VStack(alignment: .leading, spacing: 0) { Text(verbatim: i.title).font(.subheadline.weight(.medium)).lineLimit(1); Text(verbatim: when(i)).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 0)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct DayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "day", provider: SnapshotProvider()) { DayWidgetView(entry: $0).widgetFrame("today") }
            .configurationDisplayName("Mein Tag").description("Aufgaben zum Abhaken und dein nächster Termin.").supportedFamilies([.systemMedium, .systemLarge, .accessoryCircular])
    }
}

private struct DayWidgetView: View {
    let entry: SnapshotEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        let s = entry.snapshot
        let accent = Color(hex: s.accentHex)
        if family == .accessoryCircular { Ring(done: s.doneToday, total: s.doneToday + s.openTodayCount, symbol: "leaf.fill", color: accent) } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack { Label("Mein Tag", systemImage: "leaf.fill").font(.caption.weight(.semibold)).foregroundStyle(accent); Spacer(); Text(entry.date, format: .dateTime.weekday().day().month()).font(.caption).foregroundStyle(.secondary) }
                if let e = s.events.first(where: { ($0.date ?? .distantPast) > entry.date }) { Label("\(when(e)) \(e.title)", systemImage: "calendar").font(.subheadline).lineLimit(1) }
                if s.openToday.isEmpty { Text("Für heute ist nichts offen.").font(.subheadline).foregroundStyle(.secondary) }
                ForEach(s.openToday.prefix(family == .systemLarge ? 6 : 3)) { i in
                    HStack {
                        Button(intent: CompleteReminderWidgetIntent(sourceID: i.id.uuidString)) { Image(systemName: "circle").foregroundStyle(Color(hex: i.colorHex)) }.buttonStyle(.plain).accessibilityLabel("\(i.title) erledigen")
                        Text(verbatim: i.title).font(.subheadline).lineLimit(1)
                        Spacer()
                        Text(verbatim: when(i)).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

struct NextEventWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "event", provider: SnapshotProvider()) { e in ItemLines(title: "Termine", symbol: "calendar", items: e.snapshot.events.filter { $0.isAllDay || ($0.date ?? .distantPast) > e.date }, accent: Color(hex: e.snapshot.accentHex), empty: "Nichts geplant").widgetFrame("planner") }
            .configurationDisplayName("Nächster Termin").description("Deine kommenden Termine.").supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct NextReminderWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "reminder", provider: SnapshotProvider()) { e in ItemLines(title: "Erinnerungen", symbol: "checklist", items: e.snapshot.upcomingReminders, accent: Color(hex: e.snapshot.accentHex), empty: "Nichts offen").widgetFrame("reminders") }
            .configurationDisplayName("Nächste Erinnerung").description("Was als Nächstes fällig ist.").supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct NextAlarmWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "alarm", provider: SnapshotProvider()) { e in ItemLines(title: "Wecker", symbol: "alarm.fill", items: e.snapshot.alarms.filter { ($0.date ?? .distantPast) > e.date }, accent: Color(hex: e.snapshot.accentHex), empty: "Kein Wecker aktiv").widgetFrame("alarms") }
            .configurationDisplayName("Nächster Wecker").description("Wann es als Nächstes klingelt.").supportedFamilies([.systemSmall, .accessoryRectangular, .accessoryInline])
    }
}

struct ShoppingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "shopping", provider: SnapshotProvider()) { ShoppingWidgetView(snapshot: $0.snapshot).widgetFrame("shopping") }
            .configurationDisplayName("Einkaufsliste").description("Artikel direkt abhaken.").supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}

private struct ShoppingWidgetView: View {
    let snapshot: SharedSnapshot
    @Environment(\.widgetFamily) private var family
    var body: some View {
        let accent = Color(hex: snapshot.accentHex)
        if family == .accessoryCircular { Ring(done: snapshot.shoppingDone, total: snapshot.shoppingTotal, symbol: "cart.fill", color: accent) } else {
            VStack(alignment: .leading, spacing: 7) {
                HStack { Label(snapshot.shoppingName.isEmpty ? "Einkauf" : snapshot.shoppingName, systemImage: "cart.fill").font(.caption.weight(.semibold)).foregroundStyle(accent).lineLimit(1); Spacer(); Text(verbatim: "\(snapshot.shoppingDone)/\(snapshot.shoppingTotal)").font(.caption).foregroundStyle(.secondary) }
                if snapshot.shoppingOpen.isEmpty { Text("Alles erledigt").font(.subheadline).foregroundStyle(.secondary) }
                ForEach(snapshot.shoppingOpen.prefix(4)) { i in Button(intent: ToggleShoppingItemWidgetIntent(sourceID: i.id.uuidString)) { Label(i.title, systemImage: "circle").font(.subheadline).lineLimit(1) }.buttonStyle(.plain) }
                Spacer(minLength: 0)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct RoutineWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "routine", provider: SnapshotProvider()) { e in
            VStack(spacing: 6) {
                Ring(done: e.snapshot.routine?.done ?? 0, total: e.snapshot.routine?.total ?? 0, symbol: e.snapshot.routine?.symbol ?? "sparkles", color: Color(hex: e.snapshot.accentHex))
                Text(verbatim: e.snapshot.routine?.name ?? "Keine Routine").font(.caption).lineLimit(1)
            }.widgetFrame("routines")
        }.configurationDisplayName("Routine").description("Fortschritt deiner Routine.").supportedFamilies([.systemSmall])
    }
}

struct VacationWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "vacation", provider: SnapshotProvider()) { e in
            VStack(alignment: .leading, spacing: 4) {
                Label("Urlaub", systemImage: "beach.umbrella.fill").font(.caption.weight(.semibold)).foregroundStyle(Color(hex: e.snapshot.accentHex))
                Spacer(minLength: 0)
                if let start = e.snapshot.vacationStart, let end = e.snapshot.vacationEnd, end > e.date {
                    let running = start <= e.date
                    Text(verbatim: "\(Day(e.date).days(until: Day(running ? end : start)))").font(.system(size: 44, weight: .bold, design: .rounded))
                    Text(running ? "Tage übrig" : "Tage bis").font(.caption)
                    Text(verbatim: e.snapshot.vacationTitle ?? "Urlaub").font(.subheadline.weight(.medium)).lineLimit(1)
                } else { Text("Kein Urlaub geplant").font(.subheadline).foregroundStyle(.secondary) }
            }.frame(maxWidth: .infinity, alignment: .leading).widgetFrame("today")
        }.configurationDisplayName("Urlaubs-Countdown").description("Tage bis zu deinem Urlaub.").supportedFamilies([.systemSmall])
    }
}

@main
struct TageshainWidgetBundle: WidgetBundle {
    var body: some Widget {
        DayWidget()
        NextEventWidget()
        NextReminderWidget()
        NextAlarmWidget()
        ShoppingWidget()
        RoutineWidget()
        VacationWidget()
        AlarmLiveActivity()
        SessionLiveActivity()
        MoreWidgetsBundle().body
        LockAndControlsBundle().body
    }
}
