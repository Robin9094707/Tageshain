import SwiftUI
import TageshainCore

/// Durchgehende Zeitleiste über alle Tage. Der Himmel im Kopf folgt der Stunde, die gerade an der Leselinie liegt.
struct FlowTimeline: View {
    @Binding var day: Day
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @ScaledMetric(relativeTo: .caption) private var hourHeight: CGFloat = 62
    @ScaledMetric(relativeTo: .headline) private var dayHeader: CGFloat = 76
    @State private var origin = Day(.now).adding(-FlowTimeline.back)
    @State private var position = ScrollPosition(edge: .top)
    /// Minuten seit Beginn der Leiste an der Leselinie.
    @State private var focus = FlowTimeline.back * 1440
    @State private var showsDays = false
    @State private var isReady = false

    static let back = 60, ahead = 366
    private let readLine: CGFloat = 96
    private var dayHeight: CGFloat { dayHeader + 24 * hourHeight }
    private var focusDay: Day { origin.adding(focus / 1440) }
    private var focusMinute: Int { focus % 1440 }

    var body: some View {
        VStack(spacing: 10) {
            header
            DayStrip(selected: showsDays ? day : focusDay, first: origin, count: Self.back + Self.ahead) { d in
                Haptics.play(.selection)
                day = d
                if !showsDays { jump(to: d, minute: d == model.today ? TimeOfDay(.now).minutes : 7 * 60) }
            }
            if showsDays { DayOverview(day: $day, first: origin, count: Self.back + Self.ahead) { d in isReady = false; day = d; withAnimation(theme.animation) { showsDays = false } } } else { hours }
        }
        .onChange(of: model.router.timelineJump) { _, target in
            guard let target, isReady || showsDays else { return }
            if showsDays { isReady = false; withAnimation(theme.animation) { showsDays = false } } else { jump(to: target.day, minute: target.minute); finishJump() }
        }
        .onChange(of: day) { _, new in if model.router.timelineJump == nil, !showsDays, isReady, new != focusDay { jump(to: new, minute: new == model.today ? TimeOfDay(.now).minutes : 7 * 60) } }
    }

    // MARK: Kopf

    private var header: some View {
        let hour = showsDays ? Sky.hour(of: .now) : Double(focusMinute) / 60
        let shown = showsDays ? day : focusDay
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: GermanText.relative(shown, today: model.today)).font(.subheadline.weight(.semibold)).opacity(0.9).contentTransition(.opacity)
                Text(verbatim: showsDays ? GermanText.dayMonth(shown) : TimeOfDay(minutes: focusMinute).text).font(.system(size: 40, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6)
                Text(verbatim: status(shown)).font(.subheadline.weight(.medium)).lineLimit(1).opacity(0.9)
            }
            Spacer()
            VStack(spacing: 8) {
                button(showsDays ? "clock" : "square.grid.3x1.below.line.grid.1x2", showsDays ? "Stunden zeigen" : "Tage zeigen") { isReady = false; withAnimation(theme.animation) { showsDays.toggle() } }
                button("location.fill", "Zu jetzt springen") { day = model.today; if showsDays { isReady = false; withAnimation(theme.animation) { showsDays = false } } else { jump(to: model.today, minute: TimeOfDay(.now).minutes) } }
            }
        }
        .foregroundStyle(Sky.text(hour)).shadow(color: .black.opacity(Sky.isDark(hour) ? 0.3 : 0), radius: 4)
        .padding(16).frame(height: 146, alignment: .top)
        .background { Landscape(hour: hour, accent: theme.accent(at: hour), hills: 0.22, travels: true, showsTrees: true) }
        .clipShape(.rect(cornerRadius: 28, style: .continuous)).shadow(color: .black.opacity(0.1), radius: 10, y: 4)
        .padding(.horizontal)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func button(_ symbol: String, _ label: LocalizedStringKey, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.play(.tap); action() } label: { Image(systemName: symbol).font(.subheadline.weight(.semibold)).frame(width: 40, height: 40) }
            .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel(label)
    }

    private func status(_ shown: Day) -> String {
        let items = model.timeline(on: shown)
        if showsDays { return items.isEmpty ? "Frei" : items.count == 1 ? "1 Eintrag" : "\(items.count) Einträge" }
        if let now = items.first(where: { $0.start.map { $0 <= focusMinute } ?? false && focusMinute < $0.end }) { return "\(now.title) bis \(TimeOfDay(minutes: now.end % 1440).text)" }
        if let next = items.first(where: { ($0.start ?? -1) >= focusMinute }) { return "Frei bis \(TimeOfDay(minutes: next.start!).text), dann \(next.title)" }
        return "Frei bis zum Tagesende"
    }

    // MARK: Stunden

    private var hours: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(0..<(Self.back + Self.ahead), id: \.self) { index in
                    FlowDay(day: origin.adding(index), hourHeight: hourHeight, header: dayHeader).frame(height: dayHeight)
                }
            }
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: Int.self) { geo in
            let y = max(0, geo.contentOffset.y + geo.contentInsets.top + readLine)
            let index = Int(y / dayHeight)
            let inDay = max(0, y - CGFloat(index) * dayHeight - dayHeader)
            return index * 1440 + min(Int(inDay / hourHeight * 12) * 5, 1435)
        } action: { old, new in
            guard isReady else { return }
            if old / 60 != new / 60 { Haptics.play(.selection) }
            withAnimation(theme.animatesDecoration ? .easeOut(duration: 0.2) : nil) { focus = new }
            if focusDay != day { day = focusDay }
        }
        .overlay(alignment: .top) {
            // Leselinie
            HStack(spacing: 0) {
                Image(systemName: "arrowtriangle.right.fill").font(.caption2).foregroundStyle(theme.accent)
                Rectangle().fill(LinearGradient(colors: [theme.accent, theme.accent.opacity(0)], startPoint: .leading, endPoint: .trailing)).frame(width: 44, height: 1.5)
                Spacer(minLength: 0)
            }.offset(y: readLine - 6).allowsHitTesting(false).accessibilityHidden(true)
        }
        .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.04), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom).ignoresSafeArea(edges: .bottom) }
        .task { if !isReady { await restore() } }
    }

    /// Springt nach dem Aufbau der Liste zum gewählten Tag. Bis dahin zählt die Scrollposition nicht.
    private func restore() async {
        try? await Task.sleep(for: .milliseconds(60))
        if let target = model.router.timelineJump { jump(to: target.day, minute: target.minute, animated: false); finishJump() } else {
            jump(to: day, minute: day == model.today ? TimeOfDay(.now).minutes : 7 * 60, animated: false)
        }
        try? await Task.sleep(for: .milliseconds(80))
        isReady = true
    }

    /// Erst im nächsten Durchlauf löschen, damit der Tageswechsel nicht noch einmal springt.
    private func finishJump() { Task { @MainActor in model.router.timelineJump = nil } }

    private func jump(to target: Day, minute: Int, animated: Bool = true) {
        let index = min(max(origin.days(until: target), 0), Self.back + Self.ahead - 1)
        let y = max(0, CGFloat(index) * dayHeight + dayHeader + CGFloat(minute) / 60 * hourHeight - readLine + 1)
        // Weite Sprünge ohne Animation, damit nicht hunderte Tage durchlaufen.
        if animated, abs(focusDay.days(until: target)) <= 3, let animation = theme.animation { withAnimation(animation) { position.scrollTo(y: y) } } else { position.scrollTo(y: y); focus = index * 1440 + minute / 5 * 5 }
    }
}

/// Ein Tag mit fester Höhe, damit sich jede Uhrzeit genau anspringen lässt.
private struct FlowDay: View {
    let day: Day
    let hourHeight: CGFloat
    let header: CGFloat
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme
    @State private var slot: Int?

    private let rail: CGFloat = 62

    var body: some View {
        let items = model.timeline(on: day)
        VStack(spacing: 0) {
            title(items.filter { $0.start == nil }).frame(height: header, alignment: .bottom)
            grid(items.filter { $0.start != nil }).frame(height: hourHeight * 24)
        }
    }

    private func title(_ allDay: [TimelineItem]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(verbatim: "\(GermanText.weekday(day.weekday)), \(GermanText.dayMonth(day))").font(.headline).foregroundStyle(day == model.today ? AnyShapeStyle(theme.accent) : AnyShapeStyle(.primary))
                let calendar = model.workCalendar
                if let note = calendar.vacation(on: day)?.title ?? calendar.holiday(on: day)?.name { Text(verbatim: note).font(.caption).foregroundStyle(.secondary) }
            }.lineLimit(1)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(allDay) { item in
                        Button { model.open(item, on: day) } label: {
                            Label(item.title, systemImage: item.isDone ? "checkmark" : item.symbol).font(.caption.weight(.semibold)).strikethrough(item.isDone).lineLimit(1).padding(.horizontal, 10).padding(.vertical, 6)
                                .background(Color(hex: model.colorHex(for: item)).opacity(0.2), in: .capsule)
                        }.buttonStyle(.plain)
                    }
                    if allDay.isEmpty { Text(" ").font(.caption).padding(.vertical, 6) }
                }
            }.scrollIndicators(.hidden)
        }.padding(.horizontal).padding(.bottom, 8)
    }

    private func grid(_ items: [TimelineItem]) -> some View {
        let columns = TimelineBuilder.columns(items, minimum: 40)
        return ZStack(alignment: .topLeading) {
            // Zarter Himmel im Hintergrund: Nacht, Morgen, Tag, Abend.
            LinearGradient(stops: stride(from: 0.0, through: 24, by: 1.5).map { .init(color: Sky.colors($0)[1], location: $0 / 24) }, startPoint: .top, endPoint: .bottom)
                .opacity(scheme == .dark ? 0.16 : 0.3).clipShape(.rect(cornerRadius: 26)).padding(.horizontal, 8)
            Canvas { context, size in
                for hour in 0..<24 {
                    let y = CGFloat(hour) * hourHeight
                    context.draw(Text(verbatim: String(format: "%02d:00", hour)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary), at: CGPoint(x: 38, y: y + 9))
                    var line = Path()
                    line.move(to: CGPoint(x: rail, y: y)); line.addLine(to: CGPoint(x: size.width - 18, y: y))
                    context.stroke(line, with: .color(.primary.opacity(0.08)), lineWidth: 1)
                }
                var line = Path()
                line.move(to: CGPoint(x: rail, y: 0)); line.addLine(to: CGPoint(x: rail, y: size.height))
                context.stroke(line, with: .color(theme.accent.opacity(0.35)), style: .init(lineWidth: 2, lineCap: .round))
            }
            .accessibilityHidden(true)
            .contentShape(.rect)
            .onTapGesture(coordinateSpace: .local) { point in
                Haptics.play(.selection)
                withAnimation(theme.animation) { slot = slot == nil ? min(Int(point.y / hourHeight * 4) * 15, 1425) : nil }
            }
            GeometryReader { geo in
                let width = geo.size.width - rail - 32
                if let slot {
                    Button { add(at: slot) } label: { Label("Termin um \(TimeOfDay(minutes: slot).text)", systemImage: "plus").font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(height: 40) }
                        .buttonStyle(.plain).glassEffect(theme.glass.tint(theme.accent.opacity(0.35)).interactive(), in: .capsule)
                        .offset(x: rail + 14, y: CGFloat(slot) / 60 * hourHeight).zIndex(2).transition(.scale(scale: 0.7, anchor: .leading).combined(with: .opacity))
                }
                ForEach(items) { item in
                    let place = columns[item.id] ?? (0, 1)
                    let columnWidth = width / CGFloat(place.count)
                    let height = max(CGFloat(item.minutes) / 60 * hourHeight - 3, hourHeight * 0.62)
                    let y = CGFloat(item.start ?? 0) / 60 * hourHeight
                    Circle().fill(Color(hex: model.colorHex(for: item))).stroke(Color(.systemBackground), lineWidth: 2).frame(width: 12, height: 12).offset(x: rail - 6, y: y + 8).accessibilityHidden(true)
                    Button { model.open(item, on: day) } label: { FlowBlock(item: item, color: Color(hex: model.colorHex(for: item)), isTall: height > hourHeight * 0.8) }
                        .buttonStyle(.plain).frame(width: max(columnWidth - 6, 30), height: height)
                        .offset(x: rail + 14 + CGFloat(place.column) * columnWidth, y: y)
                }
                if day == model.today {
                    TimelineView(.everyMinute) { context in
                        HStack(spacing: 0) {
                            Text(verbatim: TimeOfDay(context.date).text).font(.caption2.weight(.bold).monospacedDigit()).foregroundStyle(.white).padding(.horizontal, 6).padding(.vertical, 3).background(.red, in: .capsule)
                            Rectangle().fill(.red).frame(height: 1.5)
                        }.padding(.leading, 14).padding(.trailing, 18).offset(y: CGFloat(TimeOfDay(context.date).minutes) / 60 * hourHeight - 9)
                    }.allowsHitTesting(false).accessibilityHidden(true)
                }
            }
        }
    }

    private func add(at minute: Int) {
        slot = nil
        Haptics.play(.tap)
        model.router.sheet = .event(PlannerEvent(title: "", day: day, start: TimeOfDay(minutes: minute), duration: 60))
    }
}

private struct FlowBlock: View {
    let item: TimelineItem
    let color: Color
    let isTall: Bool

    var body: some View {
        HStack(alignment: isTall ? .top : .center, spacing: 8) {
            Image(systemName: item.isDone ? "checkmark" : item.symbol).font(.caption.weight(.bold)).foregroundStyle(.white).frame(width: 26, height: 26).background(color.gradient, in: .circle)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: item.title).font(.subheadline.weight(.semibold)).strikethrough(item.isDone).lineLimit(isTall ? 2 : 1)
                if isTall { Text(verbatim: item.timeText).font(.caption).foregroundStyle(.secondary).monospacedDigit().lineLimit(1) }
            }
            Spacer(minLength: 0)
            if !isTall { Text(verbatim: TimeOfDay(minutes: item.start ?? 0).text).font(.caption).foregroundStyle(.secondary).monospacedDigit().lineLimit(1) }
        }
        .padding(.horizontal, 8).padding(.vertical, isTall ? 8 : 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isTall ? .topLeading : .leading)
        .background { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.secondarySystemGroupedBackground)).overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(LinearGradient(colors: [color.opacity(0.26), color.opacity(0.12)], startPoint: .leading, endPoint: .trailing)) } }
        .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(color.opacity(0.3), lineWidth: 0.75) }
        .opacity(item.isDone ? 0.65 : 1).contentShape(.rect)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(item.title), \(item.timeText)").accessibilityAddTraits(.isButton)
    }
}

/// Waagerechte Tagesleiste.
private struct DayStrip: View {
    let selected: Day
    let first: Day
    let count: Int
    let onSelect: (Day) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 6) {
                    ForEach(0..<count, id: \.self) { index in
                        let day = first.adding(index)
                        let isOn = day == selected
                        Button { onSelect(day) } label: {
                            VStack(spacing: 2) {
                                Text(verbatim: GermanText.shortWeekday(day.weekday)).font(.caption2.weight(.medium)).opacity(0.8)
                                Text(verbatim: "\(day.day)").font(.headline).monospacedDigit()
                            }
                            .foregroundStyle(isOn ? AnyShapeStyle(.white) : day == model.today ? AnyShapeStyle(theme.accent) : AnyShapeStyle(.primary))
                            .frame(width: 46, height: 52)
                            .background(isOn ? AnyShapeStyle(theme.accent.gradient) : AnyShapeStyle(Color(.secondarySystemGroupedBackground).opacity(0.7)), in: .rect(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain).accessibilityLabel(GermanText.long(day)).accessibilityAddTraits(isOn ? .isSelected : [])
                        .scrollTransition { content, phase in content.scaleEffect(phase.isIdentity ? 1 : 0.8).opacity(phase.isIdentity ? 1 : 0.4) }
                    }
                }.padding(.horizontal)
            }
            .scrollIndicators(.hidden).frame(height: 54).dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .onAppear { proxy.scrollTo(first.days(until: selected), anchor: .center) }
            .onChange(of: selected) { old, new in
                let index = first.days(until: new)
                if abs(old.days(until: new)) <= 14 { withAnimation(theme.animation) { proxy.scrollTo(index, anchor: .center) } } else { proxy.scrollTo(index, anchor: .center) }
            }
        }
    }
}

/// Tage im Überblick: jeder Tag als Streifen von Mitternacht bis Mitternacht.
private struct DayOverview: View {
    @Binding var day: Day
    let first: Day
    let count: Int
    let onOpen: (Day) -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(0..<count, id: \.self) { index in
                        let d = first.adding(index)
                        Button { Haptics.play(.tap); onOpen(d) } label: { row(d) }.buttonStyle(.plain)
                            .scrollTransition { content, phase in content.scaleEffect(phase.isIdentity ? 1 : 0.95).opacity(phase.isIdentity ? 1 : 0.6) }
                    }
                }.padding(.horizontal).padding(.bottom, 90)
            }
            .onAppear { proxy.scrollTo(first.days(until: day), anchor: .top) }
            .onChange(of: day) { withAnimation { proxy.scrollTo(first.days(until: day), anchor: .top) } }
        }
    }

    private func row(_ d: Day) -> some View {
        let items = model.timeline(on: d)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(verbatim: "\(GermanText.weekday(d.weekday)), \(GermanText.dayMonth(d))").font(.headline)
                Spacer()
                Text(verbatim: items.isEmpty ? "Frei" : "\(items.count)").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            }
            DayBand(segments: items.compactMap { i in i.start.map { ($0, i.minutes, Color(hex: model.colorHex(for: i))) } }).frame(height: 26)
            if !items.isEmpty { Text(verbatim: items.prefix(3).map(\.title).joined(separator: " · ") + (items.count > 3 ? " · +\(items.count - 3)" : "")).font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
        }.card()
    }
}
