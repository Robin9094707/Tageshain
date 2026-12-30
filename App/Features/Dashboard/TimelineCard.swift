import SwiftUI
import TageshainCore

extension AppModel {
    /// Die Zeitleiste steht in voller Breite auf der Startseite.
    var showsDayTimeline: Bool { settings.dashboard.contains(.timeline) && !isCompact(.timeline) }
    /// Fällige Aufgaben, die in der heutigen Zeitleiste keinen Platz haben: ohne Uhrzeit oder von früher.
    var untimedDueReminders: [Reminder] {
        let day = today
        return dueTodayReminders.filter { $0.dueDay != day || $0.dueTime == nil }
    }
}

/// Der Tag auf einen Blick: Himmelsband und darunter alles, was noch kommt. Jede Stelle führt in die große Zeitleiste.
struct TimelineCard: View {
    let visible: [DashboardCard]
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.cardTint) private var tint
    @State private var showsPast = false

    private static let timeWidth: CGFloat = 44, nodeWidth: CGFloat = 34

    var body: some View {
        TimelineView(.everyMinute) { context in content(now: TimeOfDay(context.date).minutes) }
    }

    private func content(now: Int) -> some View {
        let today = model.today
        let own = DashboardLayout.sourcesWithOwnCard(visible.filter { !(model.isCompact($0) && $0 != .nextAlarm) })
        let showsReminders = visible.contains(.reminders)
        let all = model.timeline(on: today)
        let items = all.filter { !own.contains($0.source) && !($0.source == .reminder && $0.start == nil && showsReminders) }
        let flow = DayFlow(items: items, elsewhere: all.filter { own.contains($0.source) }, now: now)
        return VStack(alignment: .leading, spacing: 14) {
            header(flow, now: now)
            band(items, now: now)
            if !flow.allDay.isEmpty { chips(flow.allDay) }
            VStack(alignment: .leading, spacing: 0) {
                if !flow.past.isEmpty {
                    Button { Haptics.play(.selection); withAnimation(theme.animation) { showsPast.toggle() } } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "chevron.right").rotationEffect(.degrees(showsPast ? 90 : 0)).frame(width: Self.timeWidth, alignment: .trailing)
                            Text(verbatim: flow.past.count == 1 ? "1 Eintrag geschafft oder vorbei" : "\(flow.past.count) Einträge geschafft oder vorbei")
                        }
                        .font(.footnote.weight(.medium)).foregroundStyle(.secondary).padding(.bottom, 8).contentShape(.rect)
                    }.buttonStyle(.soft).accessibilityValue(showsPast ? "Ausgeklappt" : "Eingeklappt")
                    if showsPast { ForEach(flow.past) { row($0, nil, now: now).transition(.opacity.combined(with: .move(edge: .top))) } }
                }
                ForEach(flow.rows) { r in
                    Group {
                        switch r {
                        case .item(let item, let phase): row(item, phase, now: now)
                        case .now: nowRow(now)
                        case .gap(let from, let minutes): gapRow(from, minutes)
                        }
                    }.transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .leading)))
                }
                footer(flow, now: now)
            }
            .animation(theme.animation, value: flow.rows.map(\.id))
        }
        .card()
    }

    // MARK: Kopf

    private func header(_ flow: DayFlow, now: Int) -> some View {
        Button { Haptics.play(.tap); model.router.openTimeline(on: model.today, minute: now) } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        CardHeader(title: "Zeitleiste", symbol: "calendar.day.timeline.left")
                        Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
                    }
                    Text(verbatim: status(flow, now: now)).font(.title3.weight(.bold)).multilineTextAlignment(.leading).contentTransition(.opacity)
                }
                Spacer(minLength: 0)
                // Der Tagesfortschritt steht nur hier, wenn er keine eigene Karte hat.
                let open = model.dueTodayReminders.count, done = model.completedTodayCount
                if !visible.contains(.progress), open + done > 0 {
                    ProgressRing(value: Double(done) / Double(open + done), color: tint ?? theme.accent, width: 6).frame(width: 48, height: 48)
                        .overlay { Text(verbatim: "\(done)/\(open + done)").font(.caption2.weight(.bold)).monospacedDigit().minimumScaleFactor(0.6) }
                        .accessibilityElement(children: .ignore).accessibilityLabel("\(done) von \(open + done) Aufgaben erledigt")
                }
            }.contentShape(.rect)
        }
        .buttonStyle(.soft).accessibilityElement(children: .combine).accessibilityHint("Öffnet die große Zeitleiste").accessibilityIdentifier("today-timeline")
    }

    private func status(_ flow: DayFlow, now: Int) -> String {
        for case .item(let item, .current) in flow.rows { return "\(item.title) bis \(TimeOfDay(minutes: item.end % 1440).text)" }
        if let end = flow.busyUntil { return "Belegt bis \(TimeOfDay(minutes: end % 1440).text)" }
        if let start = flow.nextStart { return "Frei bis \(TimeOfDay(minutes: start).text)" }
        return flow.rows.count > 1 ? "Noch etwas offen" : now >= 17 * 60 ? "Der Rest des Tages ist frei" : "Heute ist alles frei"
    }

    private func band(_ items: [TimelineItem], now: Int) -> some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                DayBand(segments: items.compactMap { i in i.start.map { ($0, i.minutes, Color(hex: model.colorHex(for: i)).opacity(i.isDone ? 0.45 : 1)) } }, now: now)
                    .contentShape(.rect)
                    .onTapGesture(coordinateSpace: .local) { point in
                        Haptics.play(.selection)
                        model.router.openTimeline(on: model.today, minute: Int(point.x / max(geo.size.width, 1) * 96) * 15)
                    }
            }.frame(height: 34)
            HStack { ForEach([0, 6, 12, 18, 24], id: \.self) { h in Text(verbatim: "\(h)"); if h < 24 { Spacer(minLength: 0) } } }
                .font(.caption2.weight(.medium)).monospacedDigit().foregroundStyle(.tertiary)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge).accessibilityHidden(true)
    }

    private func chips(_ items: [TimelineItem]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(items) { item in
                    Button { model.open(item, on: model.today) } label: {
                        Label(item.title, systemImage: item.isDone ? "checkmark" : item.symbol).font(.footnote.weight(.semibold)).strikethrough(item.isDone).lineLimit(1)
                            .padding(.horizontal, 12).padding(.vertical, 7).background(Color(hex: model.colorHex(for: item)).opacity(0.18), in: .capsule)
                    }.buttonStyle(.soft)
                }
            }
        }.scrollIndicators(.hidden).scrollClipDisabled()
    }

    // MARK: Zeilen

    /// Uhrzeit links, Linie mit Punkt in der Mitte, Inhalt rechts.
    private func line<Node: View, Label: View>(_ time: String, color: Color, dashed: Bool = false, @ViewBuilder node: () -> Node, @ViewBuilder label: () -> Label) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Text(verbatim: time).font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7).frame(width: Self.timeWidth, alignment: .trailing)
            node().frame(width: Self.nodeWidth)
                .frame(maxHeight: .infinity)
                .background {
                    Rail().stroke(color.opacity(dashed ? 0.45 : 0.55), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: dashed ? [2, 6] : []))
                }
            label().frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func row(_ item: TimelineItem, _ phase: DayFlow.Phase?, now: Int) -> some View {
        let color = Color(hex: model.colorHex(for: item))
        let isPast = phase == nil
        return line(TimeOfDay(minutes: item.start ?? 0).text, color: color) {
            ZStack {
                Circle().fill(Color(.secondarySystemGroupedBackground)).frame(width: 34, height: 34)
                if phase == .current, item.minutes > 0 {
                    Circle().stroke(color.opacity(0.25), lineWidth: 3).frame(width: 31, height: 31)
                    Circle().trim(from: 0, to: DayFlow.progress(item, now: now)).stroke(color, style: .init(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90)).frame(width: 31, height: 31)
                }
                Image(systemName: item.isDone ? "checkmark" : item.symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(.white).frame(width: 24, height: 24)
                    .background(isPast ? AnyShapeStyle(color.opacity(0.5)) : AnyShapeStyle(color.gradient), in: .circle)
            }.accessibilityHidden(true)
        } label: {
            HStack(spacing: 8) {
                Button { model.open(item, on: model.today) } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: item.title).font(.subheadline.weight(.semibold)).strikethrough(item.isDone).lineLimit(2)
                        if let detail = detail(item, phase, now: now) { Text(verbatim: detail).font(.caption).foregroundStyle(phase == .late ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary)).monospacedDigit().lineLimit(1) }
                    }
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.soft).accessibilityElement(children: .ignore).accessibilityLabel("\(item.title), \(item.timeText)").accessibilityAddTraits(.isButton)
                if item.source == .reminder, !item.isDone, let reminder = model.reminders.first(where: { $0.id == item.sourceID }) {
                    Button { withAnimation(theme.animation) { model.complete(reminder) } } label: { Image(systemName: "circle").font(.title2).foregroundStyle(color).frame(width: 34, height: 34).contentShape(.rect) }
                        .buttonStyle(.soft).accessibilityLabel("\(item.title) erledigen")
                }
            }
            .padding(.leading, 12).padding(.trailing, 8).padding(.vertical, 9).frame(minHeight: 50)
            .background(color.opacity(phase == .current ? 0.2 : isPast ? 0.05 : 0.1), in: .rect(cornerRadius: 16, style: .continuous))
            .overlay { if phase == .current { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(color.opacity(0.4), lineWidth: 1) } }
            .opacity(isPast ? 0.65 : 1).padding(.vertical, 4)
        }
    }

    private func detail(_ item: TimelineItem, _ phase: DayFlow.Phase?, now: Int) -> String? {
        switch phase {
        case .current: "Noch \(GermanText.duration(minutes: max(1, item.end - now)))"
        case .late: "Noch offen"
        case .upcoming: item.minutes > 0 ? "\(item.timeText) · \(GermanText.duration(minutes: item.minutes))" : "In \(GermanText.duration(minutes: max(1, (item.start ?? now) - now)))"
        case nil: item.minutes > 0 ? item.timeText : nil
        }
    }

    private func nowRow(_ now: Int) -> some View {
        line(TimeOfDay(minutes: now).text, color: .red) {
            Circle().fill(.red).frame(width: 11, height: 11).overlay { Circle().stroke(.red.opacity(0.25), lineWidth: 6) }
        } label: {
            HStack(spacing: 8) {
                Text("Jetzt").font(.caption.weight(.bold)).foregroundStyle(.red)
                Rectangle().fill(LinearGradient(colors: [.red.opacity(0.5), .red.opacity(0)], startPoint: .leading, endPoint: .trailing)).frame(height: 1.5)
            }.frame(minHeight: 30)
        }.accessibilityElement(children: .combine)
    }

    private func gapRow(_ from: Int, _ minutes: Int) -> some View {
        Button {
            Haptics.play(.tap)
            let start = (from + 4) / 5 * 5
            model.router.sheet = .event(PlannerEvent(title: "", day: model.today, start: TimeOfDay(minutes: min(start, 1435)), duration: max(5, min(60, minutes))))
        } label: {
            line("", color: .secondary, dashed: true) { Color.clear.frame(height: 1) } label: {
                Label("\(GermanText.duration(minutes: minutes)) frei", systemImage: "plus").font(.caption.weight(.medium)).foregroundStyle(.secondary).frame(minHeight: 32)
            }.contentShape(.rect)
        }
        .buttonStyle(.soft).accessibilityLabel("\(GermanText.duration(minutes: minutes)) frei, Termin eintragen")
    }

    /// Was nicht mehr hineinpasst, sonst ein Blick auf morgen.
    @ViewBuilder
    private func footer(_ flow: DayFlow, now: Int) -> some View {
        let tomorrow = model.today.adding(1)
        if flow.more > 0 {
            jump(flow.more == 1 ? "Noch 1 weiterer Eintrag" : "Noch \(flow.more) weitere Einträge", on: model.today, minute: now)
        } else if let first = model.timeline(on: tomorrow).first(where: { $0.start != nil && $0.source != .alarm }), let start = first.start {
            jump("Morgen ab \(TimeOfDay(minutes: start).text): \(first.title)", on: tomorrow, minute: start)
        }
    }

    private func jump(_ text: String, on day: Day, minute: Int) -> some View {
        Button { Haptics.play(.tap); model.router.openTimeline(on: day, minute: minute) } label: {
            HStack(spacing: 6) { Text(verbatim: text).lineLimit(1); Image(systemName: "arrow.right").font(.caption.weight(.bold)) }
                .font(.footnote.weight(.semibold)).foregroundStyle(tint ?? theme.accent).padding(.top, 10).padding(.leading, Self.timeWidth + Self.nodeWidth + 16).contentShape(.rect)
        }.buttonStyle(.soft)
    }
}

private struct Rail: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
    }
}
