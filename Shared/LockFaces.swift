import SwiftUI
import TageshainCore
import WidgetKit

/// Inhalte für den Sperrbildschirm. Gezeichnet wird einfarbig; iOS färbt nach dem Hintergrundbild.
enum LockContent: String, CaseIterable {
    case dayClock, day, event, tasks, alarm, commitments, countdown, shopping, grove, date, text

    init(_ content: WidgetDesign.Content) {
        switch content {
        case .countdown: self = .countdown
        case .date, .photo: self = .date
        case .nextEvent: self = .event
        case .tasks: self = .tasks
        case .commitments: self = .commitments
        case .alarm: self = .alarm
        case .grove: self = .grove
        case .text: self = .text
        }
    }

    /// Ziel in der App.
    var link: String {
        switch self {
        case .dayClock, .event, .date: "planner"
        case .tasks: "reminders"
        case .alarm: "alarms"
        case .commitments: "commitments"
        case .countdown: "countdowns"
        case .shopping: "shopping"
        case .day, .grove, .text: "today"
        }
    }
}

enum LockShape { case circular, rectangular, inline }

struct LockFace: View {
    let content: LockContent
    let snapshot: SharedSnapshot
    let date: Date
    let shape: LockShape
    var countdownID: UUID?
    var text = ""

    private var today: Day { Day(date) }
    private var minute: Int { TimeOfDay(date).minutes }
    private var event: SharedSnapshot.Item? { snapshot.events.first { $0.isAllDay ? $0.date.map { Day($0) >= today } ?? false : ($0.date ?? .distantPast) > date } }
    private var alarm: SharedSnapshot.Item? { snapshot.alarms.first { ($0.date ?? .distantPast) > date } }
    private var plan: [SharedSnapshot.DayPlan.Entry] { snapshot.plan(on: today)?.entries ?? [] }
    private var next: SharedSnapshot.DayPlan.Entry? { plan.first { ($0.start ?? -1) >= minute && !$0.isDone } }
    private var countdown: Countdown? { snapshot.countdown(countdownID, at: date) }
    private var dayTotal: Int { snapshot.doneToday + snapshot.openTodayCount }

    var body: some View {
        switch shape {
        case .circular: circular
        case .rectangular: rectangular.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        case .inline: inline
        }
    }

    // MARK: Rund

    @ViewBuilder
    private var circular: some View {
        switch content {
        case .dayClock: DayClock(entries: plan, date: date)
        case .day: LockRing(value: share(snapshot.doneToday, dayTotal)) { center("leaf.fill", dayTotal == 0 ? "–" : "\(snapshot.doneToday)/\(dayTotal)") }
        case .tasks: LockRing(value: share(snapshot.doneToday, dayTotal)) { center("checklist", "\(snapshot.openTodayCount)") }
        case .shopping: LockRing(value: share(snapshot.shoppingDone, snapshot.shoppingTotal)) { center("cart.fill", "\(max(snapshot.shoppingTotal - snapshot.shoppingDone, 0))") }
        case .commitments:
            let items = snapshot.commitments(on: today), done = items.filter(\.isDone).count
            LockRing(value: share(done, items.count)) { center("checkmark.seal.fill", items.isEmpty ? "–" : "\(done)/\(items.count)") }
        case .countdown:
            if let c = countdown, let face = c.display(now: date) {
                LockRing(value: c.progress(on: today)) { if face.value == "0" { Image(systemName: "party.popper.fill").font(.title2) } else { center(c.symbol, face.value) } }
            } else { disc { center("gift.fill", "–") } }
        case .grove: disc { center("tree.fill", "\(snapshot.grove(on: today).reduce(0, +))") }
        case .event: disc { center(event?.symbol ?? "calendar", event.map { $0.isAllDay ? "Tag" : clock($0.date) } ?? "frei") }
        case .alarm: disc { center("alarm.fill", alarm.map { clock($0.date) } ?? "aus") }
        case .date, .text: disc { VStack(spacing: -2) { Text(verbatim: GermanText.shortWeekday(today.weekday).uppercased()).font(.system(size: 12, weight: .bold)).widgetAccentable(); Text(verbatim: "\(today.day)").font(.system(size: 28, weight: .semibold, design: .rounded)) } }
        }
    }

    private func share(_ done: Int, _ total: Int) -> Double { total == 0 ? 0 : Double(done) / Double(total) }
    private func clock(_ date: Date?) -> String { date.map { TimeOfDay($0).text } ?? "" }
    private func disc<C: View>(@ViewBuilder _ content: () -> C) -> some View { ZStack { Circle().fill(.primary.opacity(0.16)); content().padding(4) } }
    private func center(_ symbol: String, _ value: String) -> some View {
        VStack(spacing: 1) {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).widgetAccentable()
            Text(verbatim: value).font(.system(size: 17, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
    }

    // MARK: Breit

    @ViewBuilder
    private var rectangular: some View {
        switch content {
        case .dayClock:
            VStack(alignment: .leading, spacing: 5) {
                title(next.map { "\(TimeOfDay(minutes: $0.start ?? 0).text) \($0.title)" } ?? "Der Rest ist frei", next?.symbol ?? "leaf.fill")
                LockBand(entries: plan, minute: minute).frame(height: 14)
                HStack { Text(verbatim: "0"); Spacer(); Text(verbatim: "12"); Spacer(); Text(verbatim: "24") }.font(.system(size: 9, weight: .medium)).opacity(0.7)
            }
        case .day:
            VStack(alignment: .leading, spacing: 4) {
                title("Mein Tag", "leaf.fill")
                bar(share(snapshot.doneToday, dayTotal))
                detail(dayTotal == 0 ? "Nichts fällig" : snapshot.openTodayCount == 0 ? "Alles erledigt" : "\(snapshot.doneToday) von \(dayTotal) erledigt")
            }
        case .event:
            HStack(spacing: 8) {
                Capsule().frame(width: 4).widgetAccentable()
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: event?.title ?? "Nichts geplant").font(.headline).lineLimit(2).minimumScaleFactor(0.8)
                    if let e = event { detail(when(e)) }
                }
            }
        case .alarm:
            HStack(spacing: 10) {
                Image(systemName: "alarm.fill").font(.title2).widgetAccentable()
                VStack(alignment: .leading, spacing: -1) {
                    Text(verbatim: alarm.map { clock($0.date) } ?? "Aus").font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
                    detail(alarm.map { "\(GermanText.relative(Day($0.date ?? date), today: today)) · \($0.title)" } ?? "Kein Wecker aktiv")
                }
            }
        case .tasks: list("Heute", "checklist", snapshot.openToday.map { ($0.title, false) }, "Nichts mehr offen")
        case .shopping: list(snapshot.shoppingName.isEmpty ? "Einkauf" : snapshot.shoppingName, "cart.fill", snapshot.shoppingOpen.map { ($0.title, false) }, "Alles im Korb")
        case .commitments: list("Dranbleiben", "checkmark.seal.fill", snapshot.commitments(on: today).sorted { !$0.isDone && $1.isDone }.map { ($0.title, $0.isDone) }, "Heute steht nichts an")
        case .countdown:
            if let c = countdown, let face = c.display(now: date) {
                HStack(spacing: 10) {
                    if face.value == "0" { Image(systemName: "party.popper.fill").font(.largeTitle).widgetAccentable() } else { Text(verbatim: face.value).font(.system(size: 40, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5).widgetAccentable() }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: c.title).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                        detail(face.label)
                        bar(c.progress(on: today))
                    }
                }
            } else { title("Noch keine Vorfreude", "gift.fill") }
        case .grove:
            let counts = snapshot.grove(on: today)
            VStack(alignment: .leading, spacing: 3) {
                title("Mein Hain · \(counts.reduce(0, +))", "tree.fill")
                HStack(alignment: .bottom, spacing: 5) {
                    ForEach(0..<7, id: \.self) { i in
                        VStack(spacing: 2) {
                            Spacer(minLength: 0)
                            Capsule().opacity(counts[i] == 0 ? 0.25 : 1).frame(height: 5 + 6 * Double(min(counts[i], 4)))
                            Text(verbatim: String(GermanText.shortWeekday(i + 1).prefix(1))).font(.system(size: 9, weight: i + 1 == today.weekday ? .black : .medium))
                        }.frame(maxWidth: .infinity)
                    }
                }
            }
        case .date:
            HStack(spacing: 10) {
                Text(verbatim: "\(today.day)").font(.system(size: 46, weight: .bold, design: .rounded)).widgetAccentable()
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: GermanText.weekday(today.weekday)).font(.headline)
                    detail("\(GermanText.months[today.month - 1])")
                    if let next { detail("\(TimeOfDay(minutes: next.start ?? 0).text) \(next.title)") }
                }
            }
        case .text: Text(verbatim: text.isEmpty ? "Dein Text" : text).font(.system(.headline, design: .serif)).lineLimit(3).minimumScaleFactor(0.7)
        }
    }

    private func title(_ text: String, _ symbol: String) -> some View { Label { Text(verbatim: text) } icon: { Image(systemName: symbol) }.font(.headline).lineLimit(1).minimumScaleFactor(0.8).widgetAccentable() }
    private func detail(_ text: String) -> some View { Text(verbatim: text).font(.subheadline).lineLimit(1).minimumScaleFactor(0.8).opacity(0.85) }
    private func bar(_ value: Double) -> some View {
        GeometryReader { geo in
            Capsule().opacity(0.25).overlay(alignment: .leading) { Capsule().frame(width: max(geo.size.height, geo.size.width * min(max(value, 0), 1))).opacity(value > 0 ? 1 : 0) }
        }.frame(height: 6)
    }
    private func when(_ item: SharedSnapshot.Item) -> String {
        guard let start = item.date else { return "" }
        let day = GermanText.relative(Day(start), today: today)
        return item.isAllDay ? day : "\(day), \(clock(start)) Uhr"
    }
    private func list(_ name: String, _ symbol: String, _ items: [(String, Bool)], _ empty: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            title(name, symbol)
            if items.isEmpty { detail(empty) }
            ForEach(Array(items.prefix(2).enumerated()), id: \.offset) { _, item in
                Label { Text(verbatim: item.0).strikethrough(item.1) } icon: { Image(systemName: item.1 ? "checkmark.circle.fill" : "circle") }.font(.subheadline).lineLimit(1)
            }
        }
    }

    // MARK: Zeile über der Uhr

    private var inline: some View {
        let line: (String, String) = switch content {
        case .dayClock, .date: next.map { ("\(TimeOfDay(minutes: $0.start ?? 0).text) \($0.title)", $0.symbol) } ?? ("Der Rest ist frei", "leaf.fill")
        case .day, .tasks: (snapshot.openTodayCount == 0 ? "Alles erledigt" : "\(snapshot.openTodayCount) offen", "checklist")
        case .event: event.map { ("\($0.isAllDay ? "" : clock($0.date) + " ")\($0.title)", "calendar") } ?? ("Nichts geplant", "calendar")
        case .alarm: (alarm.map { "Wecker \(clock($0.date))" } ?? "Kein Wecker", "alarm.fill")
        case .commitments: { let i = snapshot.commitments(on: today); return ("\(i.filter(\.isDone).count) von \(i.count) geschafft", "checkmark.seal.fill") }()
        case .countdown: countdown.map { c in let f = c.display(now: date) ?? ("0", "Vorbei"); return (f.0 == "0" ? "\(c.title): \(f.1)" : "\(f.0) \(f.1): \(c.title)", c.symbol) } ?? ("Keine Vorfreude", "gift.fill")
        case .shopping: ("\(max(snapshot.shoppingTotal - snapshot.shoppingDone, 0)) Artikel offen", "cart.fill")
        case .grove: ("\(snapshot.grove(on: today).reduce(0, +)) diese Woche", "tree.fill")
        case .text: (text.isEmpty ? "Tageshain" : text, "quote.opening")
        }
        return Label { Text(verbatim: line.0) } icon: { Image(systemName: line.1) }
    }
}

struct LockRing<Content: View>: View {
    let value: Double
    @ViewBuilder var content: Content
    var body: some View {
        ZStack {
            Circle().stroke(.primary.opacity(0.25), lineWidth: 5)
            Circle().trim(from: 0, to: min(max(value, 0), 1)).stroke(.primary, style: .init(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90)).widgetAccentable()
            content.padding(9)
        }.padding(2.5)
    }
}

/// 24-Stunden-Uhr: Einträge als Bögen, ein Punkt zeigt die aktuelle Zeit, in der Mitte Sonne oder Mond.
struct DayClock: View {
    let entries: [SharedSnapshot.DayPlan.Entry]
    let date: Date
    var body: some View {
        let minute = TimeOfDay(date).minutes
        ZStack {
            Canvas { context, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2), r = min(size.width, size.height) / 2 - 5
                func arc(_ from: Double, _ to: Double) -> Path { Path { $0.addArc(center: c, radius: r, startAngle: .degrees(from / 4 + 90), endAngle: .degrees(to / 4 + 90), clockwise: false) } }
                context.stroke(arc(0, 1440), with: .color(.primary.opacity(0.22)), lineWidth: 5)
                for e in entries { if let s = e.start { context.stroke(arc(Double(s), Double(min(s + max(e.minutes, 12), 1440))), with: .color(.primary.opacity(0.75)), style: .init(lineWidth: 5)) } }
                let a = Double(minute) / 4 * .pi / 180 + .pi / 2
                let p = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
                context.blendMode = .clear
                context.fill(Path(ellipseIn: CGRect(x: p.x - 6.5, y: p.y - 6.5, width: 13, height: 13)), with: .color(.black))
                context.blendMode = .normal
                context.fill(Path(ellipseIn: CGRect(x: p.x - 4.5, y: p.y - 4.5, width: 9, height: 9)), with: .color(.primary))
            }
            Image(systemName: Sky.stars(Double(minute) / 60) > 0.5 ? "moon.stars.fill" : "sun.max.fill").font(.system(size: 22, weight: .semibold)).widgetAccentable()
        }.accessibilityElement().accessibilityLabel("Tagesuhr")
    }
}

private struct LockBand: View {
    let entries: [SharedSnapshot.DayPlan.Entry]
    let minute: Int
    var body: some View {
        Canvas { context, size in
            let bar = CGRect(x: 0, y: 3, width: size.width, height: size.height - 6)
            context.fill(Path(roundedRect: bar, cornerRadius: 4), with: .color(.primary.opacity(0.22)))
            for e in entries { if let s = e.start {
                let x = size.width * Double(s) / 1440
                context.fill(Path(roundedRect: CGRect(x: x, y: 3, width: max(3, size.width * Double(min(e.minutes, 1440 - s)) / 1440 - 1), height: bar.height), cornerRadius: 3), with: .color(.primary.opacity(0.75)))
            } }
            let x = size.width * Double(minute) / 1440
            context.blendMode = .clear
            context.fill(Path(CGRect(x: x - 3.5, y: 0, width: 7, height: size.height)), with: .color(.black))
            context.blendMode = .normal
            context.fill(Path(roundedRect: CGRect(x: x - 1.5, y: 0, width: 3, height: size.height), cornerRadius: 1.5), with: .color(.primary))
        }
    }
}
