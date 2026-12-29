import SwiftUI
import TageshainCore

extension AppModel {
    func newDeparture(on day: Day) -> Departure {
        var d = Departure()
        let hour = TimeOfDay(.now).hour
        // Spätabends lieber gleich für morgen früh.
        d.day = day == today && hour >= 21 ? day.adding(1) : day
        d.arrival = TimeOfDay(d.day == today ? min(hour + 2, 23) : 9)
        d.steps = Array(Departure.suggestions[1...2]).map { Departure.Step($0.title, minutes: $0.minutes, symbol: $0.symbol) }
        return d
    }

    /// Nächstes Losgehen innerhalb des kommenden Tages, für die Startseite.
    var nextDeparture: (item: Departure, day: Day)? {
        let limit = Date.now.addingTimeInterval(24 * 3600)
        return sortedDepartures.first { $0.item.startDate(on: $0.day) < limit }
    }

    var sortedDepartures: [(item: Departure, day: Day)] {
        let now = Date.now, calendar = workCalendar
        return departures.compactMap { d in d.nextDay(now: now, calendar: calendar).map { (d, $0) } }
            .sorted { $0.0.arrivalDate(on: $0.1) < $1.0.arrivalDate(on: $1.1) }
    }
}

enum DepartureText {
    static func slack(_ minutes: Int) -> String {
        switch minutes {
        case 1...: "\(GermanText.duration(minutes: minutes)) Luft"
        case 0: "Genau in der Zeit"
        default: "\(GermanText.duration(minutes: -minutes)) hinterher"
        }
    }
    static func remaining(_ date: Date, now: Date) -> String {
        let minutes = Int((date.timeIntervalSince(now) / 60).rounded(.up))
        return minutes <= 0 ? "Jetzt" : minutes >= 1440 ? "\(minutes / 1440) T. \(minutes % 1440 / 60) Std." : GermanText.duration(minutes: minutes)
    }
    static func color(_ slack: Int) -> Color { slack >= 5 ? Color(hex: "#3E9D6A") : slack >= 0 ? Color(hex: "#D08A22") : Color(hex: "#C8493F") }
}

struct DepartureCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        if let next = model.nextDeparture {
            Button { Haptics.play(.tap); model.router.sheet = .runDeparture(next.item.id) } label: {
                TimelineView(.everyMinute) { context in
                    let leave = next.item.leaveDate(on: next.day)
                    VStack(alignment: .leading, spacing: 12) {
                        CardHeader(title: "Losgehen", symbol: "figure.walk")
                        HStack(alignment: .firstTextBaseline) {
                            Text(verbatim: TimeOfDay(leave).text).font(.system(.largeTitle, design: .rounded, weight: .bold)).monospacedDigit()
                            Text(verbatim: next.item.title).font(.headline).lineLimit(1)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                        DepartureBar(item: next.item, day: next.day, now: context.date).frame(height: 14)
                        Text(verbatim: summary(next, now: context.date)).font(.subheadline).foregroundStyle(.secondary)
                    }.card()
                }
            }.buttonStyle(.soft).accessibilityElement(children: .combine)
        }
    }

    private func summary(_ next: (item: Departure, day: Day), now: Date) -> String {
        let start = next.item.startDate(on: next.day)
        if now < start { return "Fang um \(TimeOfDay(start).text) Uhr an\(next.day == model.today ? "" : " (\(GermanText.relative(next.day, today: model.today)))")" }
        guard let current = next.item.current(on: next.day, now: now) else { return "" }
        return current.role == .leave ? "Du kannst losgehen" : "Jetzt: \(current.title), \(DepartureText.slack(next.item.slack(on: next.day, now: now)))"
    }
}

/// Der ganze Ablauf als ein Streifen, mit einer Marke für jetzt.
private struct DepartureBar: View {
    let item: Departure
    let day: Day
    let now: Date
    var body: some View {
        let start = item.startDate(on: day), total = max(item.arrivalDate(on: day).timeIntervalSince(start), 60)
        let moments = item.moments(on: day).filter { $0.role != .arrive }
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                HStack(spacing: 2) {
                    ForEach(moments) { m in
                        let done = { if case .step(let id) = m.role { item.isChecked(id, on: day) } else { false } }()
                        Rectangle().fill(Color(hex: item.colorHex).opacity(m.role == .leave ? 0.95 : done ? 0.75 : 0.32))
                            .frame(width: max(0, (geo.size.width - CGFloat(moments.count - 1) * 2) * m.end.timeIntervalSince(m.start) / total))
                    }
                }.clipShape(.capsule)
                let p = now.timeIntervalSince(start) / total
                if p > 0, p < 1 { Capsule().fill(.red).frame(width: 3, height: geo.size.height + 8).offset(x: geo.size.width * p) }
            }.frame(maxHeight: .infinity)
        }.accessibilityHidden(true)
    }
}

/// Live-Ansicht: was jetzt dran ist und wie viel Luft bleibt.
struct DepartureView: View {
    let id: UUID
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var editing: Departure?

    var body: some View {
        NavigationStack {
            Group {
                if let item = model.departures.first(where: { $0.id == id }) {
                    let day = item.nextDay(now: .now, calendar: model.workCalendar) ?? item.day
                    ScrollView {
                        TimelineView(.periodic(from: .now, by: 10)) { context in
                            VStack(spacing: 18) {
                                hero(item, day, context.date)
                                steps(item, day, context.date)
                            }.padding()
                        }
                    }
                } else { ContentUnavailableView("Nicht mehr vorhanden", systemImage: "figure.walk") }
            }
            .frame(maxWidth: .infinity).themedBackground()
            .navigationTitle("Losgehen").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { dismiss() } }
                ToolbarItem { Button("Bearbeiten", systemImage: "pencil") { editing = model.departures.first { $0.id == id } } }
            }
            .sheet(item: $editing) { DepartureEditor(item: $0) }
        }
    }

    private func hero(_ item: Departure, _ day: Day, _ now: Date) -> some View {
        let leave = item.leaveDate(on: day), slack = item.slack(on: day, now: now)
        let hasStarted = now >= item.startDate(on: day), isOver = now >= item.arrivalDate(on: day)
        let color = hasStarted ? DepartureText.color(slack) : Color(hex: item.colorHex)
        let span = max(leave.timeIntervalSince(item.startDate(on: day)), 60)
        return VStack(spacing: 14) {
            ZStack {
                ProgressRing(value: hasStarted ? 1 - max(0, leave.timeIntervalSince(now)) / span : 0, color: color, width: 16)
                VStack(spacing: 2) {
                    Text(isOver ? "Angekommen?" : "Losgehen in").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    Text(verbatim: isOver ? "✓" : DepartureText.remaining(leave, now: now)).font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.5)
                    Text(verbatim: "um \(TimeOfDay(leave).text) Uhr").font(.subheadline).foregroundStyle(.secondary)
                }.padding(30)
            }.frame(width: 230, height: 230)
            if hasStarted, !isOver { Text(verbatim: DepartureText.slack(slack)).font(.headline).foregroundStyle(.white).padding(.horizontal, 18).padding(.vertical, 10).background(color.mix(with: .black, by: 0.15), in: .capsule).contentTransition(.numericText()) }
            Text(verbatim: "\(item.title), \(GermanText.relative(day, today: model.today)) \(item.arrival.text) Uhr").font(.title3.weight(.semibold)).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 8)
        .animation(theme.animation, value: slack)
        .accessibilityElement(children: .combine)
    }

    private func steps(_ item: Departure, _ day: Day, _ now: Date) -> some View {
        let current = item.current(on: day, now: now)
        return VStack(spacing: 0) {
            ForEach(item.moments(on: day)) { m in
                let stepID: UUID? = { if case .step(let id) = m.role { id } else { nil } }()
                let done = stepID.map { item.isChecked($0, on: day) } ?? false
                let isCurrent = m.id == current?.id && now >= item.startDate(on: day)
                Button {
                    guard let stepID else { return }
                    var copy = item
                    copy.toggle(stepID, on: day)
                    model.save(copy)
                    Haptics.play(done ? .tap : .success)
                } label: {
                    HStack(spacing: 14) {
                        Text(verbatim: TimeOfDay(m.start).text).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary).frame(minWidth: 48, alignment: .leading)
                        Image(systemName: done ? "checkmark" : m.symbol).font(.body.weight(.semibold)).contentTransition(.symbolEffect(.replace))
                            .foregroundStyle(done || isCurrent ? .white : Color(hex: item.colorHex)).frame(width: 42, height: 42)
                            .background(done || isCurrent ? AnyShapeStyle(Color(hex: item.colorHex).gradient) : AnyShapeStyle(Color(hex: item.colorHex).opacity(0.16)), in: .circle)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: m.title).font(isCurrent ? .headline : .body).strikethrough(done).foregroundStyle(done ? .secondary : .primary)
                            if m.role != .arrive { Text(verbatim: detail(m, item)).font(.footnote).foregroundStyle(.secondary) }
                        }
                        Spacer(minLength: 0)
                        if stepID != nil { Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(done ? Color(hex: item.colorHex) : .secondary) }
                    }.padding(.vertical, 9).contentShape(.rect)
                }
                .buttonStyle(.soft).disabled(stepID == nil)
                .accessibilityElement(children: .ignore).accessibilityLabel("\(TimeOfDay(m.start).text) Uhr, \(m.title)").accessibilityValue(done ? "Erledigt" : isCurrent ? "Jetzt" : "").accessibilityAddTraits(stepID == nil ? [] : .isButton)
            }
        }
        .animation(theme.animation, value: item.checked).card()
    }

    private func detail(_ m: Departure.Moment, _ item: Departure) -> String {
        m.role == .leave ? "\(GermanText.duration(minutes: item.travelMinutes)) Weg" + (item.bufferMinutes > 0 ? " + \(item.bufferMinutes) Min. Puffer" : "") : GermanText.duration(minutes: Int(m.end.timeIntervalSince(m.start) / 60))
    }
}

struct DepartureEditor: View {
    @State var item: Departure
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private var exists: Bool { model.departures.contains { $0.id == item.id } }

    var body: some View {
        EditorFrame(title: exists ? "Losgehen bearbeiten" : "Pünktlich losgehen", canSave: !item.title.trimmingCharacters(in: .whitespaces).isEmpty, onSave: save) {
            Section {
                HStack(spacing: 16) {
                    result("Anfangen", item.startDate(on: item.day), "play.fill")
                    Divider()
                    result("Losgehen", item.leaveDate(on: item.day), "figure.walk")
                    Divider()
                    result("Da sein", item.arrivalDate(on: item.day), "mappin")
                }.padding(.vertical, 6)
            }
            Section("Wann musst du wo sein?") {
                TextField("Zum Beispiel Zahnarzt", text: $item.title).accessibilityIdentifier("title")
                DayField(title: "Tag", day: $item.day)
                TimeField(title: "Ankommen um", time: $item.arrival)
            }
            Section("Weg") {
                Stepper(value: $item.travelMinutes, in: 0...600, step: 5) { LabeledContent("Unterwegs", value: GermanText.duration(minutes: item.travelMinutes)) }
                Stepper(value: $item.bufferMinutes, in: 0...120, step: 5) { LabeledContent("Puffer", value: GermanText.duration(minutes: item.bufferMinutes)) }
            }
            Section {
                ForEach($item.steps) { $step in
                    HStack(spacing: 12) {
                        Image(systemName: step.symbol).foregroundStyle(Color(hex: item.colorHex)).frame(width: 26).accessibilityHidden(true)
                        TextField("Schritt", text: $step.title)
                        Stepper(value: $step.minutes, in: 1...240, step: step.minutes < 10 ? 1 : 5) { Text(verbatim: "\(step.minutes) Min.").font(.subheadline).foregroundStyle(.secondary).monospacedDigit() }
                            .fixedSize().accessibilityLabel("Dauer von \(step.title)")
                    }
                }
                .onDelete { item.steps.remove(atOffsets: $0) }
                .onMove { item.steps.move(fromOffsets: $0, toOffset: $1) }
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(Departure.suggestions.filter { s in !item.steps.contains { $0.title == s.title } }) { s in
                            Button { withAnimation { item.steps.append(.init(s.title, minutes: s.minutes, symbol: s.symbol)) }; Haptics.play(.added) } label: { Label(s.title, systemImage: s.symbol).font(.subheadline) }.buttonStyle(.bordered).buttonBorderShape(.capsule)
                        }
                        Button { withAnimation { item.steps.append(.init()) } } label: { Label("Eigener Schritt", systemImage: "plus").font(.subheadline) }.buttonStyle(.bordered).buttonBorderShape(.capsule)
                    }
                }.scrollIndicators(.hidden)
            } header: { Text("Vorher erledigen") } footer: { Text("Halte einen Schritt gedrückt, um ihn zu verschieben. Wische nach links, um ihn zu entfernen.") }
            Section {
                RecurrenceEditor(rule: $item.recurrence, start: item.day)
                Toggle("Bei jedem Schritt erinnern", isOn: $item.notifies)
            }
            Section("Darstellung") {
                SymbolField(symbol: $item.symbol)
                ColorField(title: "Farbe", hex: $item.colorHex)
            }
            if exists { Section { Button("Löschen", systemImage: "trash", role: .destructive) { model.delete(item); dismiss() } } }
        }
    }

    private func result(_ title: LocalizedStringKey, _ date: Date, _ symbol: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).foregroundStyle(Color(hex: item.colorHex)).accessibilityHidden(true)
            Text(verbatim: TimeOfDay(date).text).font(.system(.title2, design: .rounded, weight: .bold)).monospacedDigit().contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6)
            Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity).animation(.smooth(duration: 0.3), value: date).accessibilityElement(children: .combine)
    }

    private func save() {
        item.steps.removeAll { $0.title.trimmingCharacters(in: .whitespaces).isEmpty }
        model.save(item)
        model.router.toast = Toast(symbol: item.symbol, title: item.title, text: "Losgehen um \(TimeOfDay(item.leaveDate(on: item.day)).text) Uhr", colorHex: item.colorHex)
        if item.notifies { Task { await model.notifications.requestAuthorization(); model.scheduleSync() } }
    }
}

struct DepartureListView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let upcoming = model.sortedDepartures
        let past = model.departures.filter { d in !upcoming.contains { $0.item.id == d.id } }.sorted { $0.day > $1.day }
        Group {
            if model.departures.isEmpty {
                EmptyHint(title: "Nie wieder hetzen", symbol: "figure.walk", text: "Sag, wann du wo sein musst. Tageshain rechnet zurück und zeigt dir, wann du womit anfängst.", actionTitle: "Ersten Ablauf planen", action: add).frame(maxHeight: .infinity)
            } else {
                List {
                    ForEach(upcoming, id: \.item.id) { entry in
                        Button { model.router.sheet = .runDeparture(entry.item.id) } label: { row(entry.item, "\(GermanText.relative(entry.day, today: model.today)), losgehen um \(TimeOfDay(entry.item.leaveDate(on: entry.day)).text) Uhr") }.buttonStyle(.plain)
                            .swipeActions { Button("Löschen", systemImage: "trash", role: .destructive) { model.delete(entry.item) } }
                    }
                    if !past.isEmpty {
                        Section("Vergangen") {
                            ForEach(past) { d in
                                Button { var copy = d; copy.id = UUID(); copy.day = model.today.adding(1); copy.checked = []; copy.checkedDay = nil; model.router.sheet = .departure(copy) } label: { row(d, "\(GermanText.relative(d.day, today: model.today)). Antippen, um es neu zu planen") }.buttonStyle(.plain)
                                    .swipeActions { Button("Löschen", systemImage: "trash", role: .destructive) { model.delete(d) } }
                            }
                        }
                    }
                }.scrollContentBackground(.hidden).contentMargins(.bottom, 80)
                    .overlay(alignment: .bottomTrailing) { FloatingAddButton(label: "Losgehen planen", action: add) }
            }
        }.frame(maxWidth: .infinity).themedBackground().navigationTitle("Losgehen").navigationBarTitleDisplayMode(.inline)
    }

    private func add() { model.router.sheet = .departure(model.newDeparture(on: model.today)) }

    private func row(_ d: Departure, _ text: String) -> some View {
        HStack(spacing: 14) {
            SymbolBadge(symbol: d.symbol, color: Color(hex: d.colorHex))
            VStack(alignment: .leading, spacing: 2) { Text(verbatim: d.title).font(.headline); Text(verbatim: text).font(.subheadline).foregroundStyle(.secondary) }
            Spacer(minLength: 0)
        }.contentShape(.rect)
    }
}
