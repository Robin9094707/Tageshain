import SwiftUI
import TageshainCore
import UniformTypeIdentifiers

struct PlannerView: View {
    enum Mode: String, CaseIterable { case flow = "Zeitleiste", day = "Tag", week = "Woche", month = "Monat", list = "Kommend" }
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var mode: Mode = .flow
    @State private var showsTemplates = false
    @State private var showsImport = false
    @State private var showsCalendarImport = false
    @State private var isDuplicating = false
    @State private var target = Day(.now)
    @State private var importResult: ICSCalendar.ImportResult?

    var body: some View {
        @Bindable var router = model.router
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Ansicht", selection: $mode) { ForEach(Mode.allCases, id: \.self) { Text(verbatim: $0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).padding(.horizontal).padding(.bottom, 8)
                switch mode {
                case .flow: FlowTimeline(day: $router.plannerDay).arrival(.planner)
                case .day:
                    DayNavigator(day: $router.plannerDay, step: 1)
                    DayTimeline(day: router.plannerDay)
                case .week:
                    DayNavigator(day: $router.plannerDay, step: 7)
                    WeekView(day: $router.plannerDay) { mode = .day }
                case .month: MonthView(day: $router.plannerDay) { mode = .flow }
                case .list: UpcomingView()
                }
            }
            .animation(theme.animation, value: mode)
            .onChange(of: router.timelineJump, initial: true) { _, jump in if jump != nil { mode = .flow } }
            .themedBackground()
            .navigationTitle("Planung").navigationBarTitleDisplayMode(.inline)
            .overlay(alignment: .bottomTrailing) { PlusButton() }
            .toolbar {
                // Die Zeitleiste hat dafür schon ihren Pfeil.
                if mode != .flow { ToolbarItem(placement: .topBarLeading) { Button("Heute") { Haptics.play(.tap); router.plannerDay = model.today } } }
                ToolbarItem {
                    Menu("Mehr", systemImage: "ellipsis") {
                        Button("Zeitblock", systemImage: "rectangle.stack.badge.plus") { add(.block) }
                        Button("Pause", systemImage: "cup.and.saucer") { add(.pause) }
                        if model.settings.householdEnabled { Button("Abholtermin / Haushalt", systemImage: "trash") { add(.household) } }
                        Divider()
                        Button("Tag duplizieren …", systemImage: "plus.square.on.square") { target = router.plannerDay.adding(1); isDuplicating = true }
                        Button("Vorlagen", systemImage: "square.on.square.dashed") { showsTemplates = true }
                        Divider()
                        Button("ICS-Datei importieren …", systemImage: "square.and.arrow.down") { showsImport = true }
                        Button("Aus Apple Kalender kopieren …", systemImage: "calendar.badge.checkmark") { showsCalendarImport = true }
                    }
                }
            }
            .sheet(isPresented: $showsTemplates) { TemplatesView(day: router.plannerDay) }
            .sheet(isPresented: $showsCalendarImport) { CalendarImportView() }
            .sheet(isPresented: $isDuplicating) {
                EditorFrame(title: "Tag duplizieren", onSave: {
                    model.save(PlannerLogic.duplicate(day: router.plannerDay, to: target, events: model.events, calendar: model.workCalendar))
                    router.plannerDay = target
                }) {
                    LabeledContent("Von", value: GermanText.long(router.plannerDay))
                    DayField(title: "Nach", day: $target)
                }.presentationDetents([.medium])
            }
            .fileImporter(isPresented: $showsImport, allowedContentTypes: [UTType(filenameExtension: "ics") ?? .calendarEvent]) { result in
                guard case .success(let url) = result else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 10_000_000,
                      let data = try? Data(contentsOf: url) else {
                    model.alertMessage = "Die Datei konnte nicht gelesen werden."
                    return
                }
                importResult = ICSCalendar.importEvents(String(decoding: data, as: UTF8.self))
            }
            .sheet(isPresented: Binding(get: { importResult != nil }, set: { if !$0 { importResult = nil } })) {
                if let importResult { ICSPreview(result: importResult) }
            }
        }
    }

    private func add(_ style: PlannerEvent.Style) {
        let day = model.router.plannerDay
        var e = PlannerEvent(title: "", day: day, start: TimeOfDay(day == model.today ? min(TimeOfDay(.now).hour + 1, 23) : 9), duration: style == .pause ? 30 : 60, style: style)
        switch style {
        case .pause: e.symbol = "cup.and.saucer.fill"
        case .block: e.symbol = "rectangle.fill"
        case .household:
            e.symbol = "trash.fill"
            e.isAllDay = true
            e.eveningBefore = true
            e.categoryID = ItemCategory.householdID
        case .event: break
        }
        model.router.sheet = .event(e)
    }
}

struct DayNavigator: View {
    @Binding var day: Day
    let step: Int
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack {
            Button("Zurück", systemImage: "chevron.left") { day = day.adding(-step) }
            Spacer()
            VStack(spacing: 2) {
                if step == 1 {
                    Text(verbatim: GermanText.long(day)).font(.headline)
                    let calendar = model.workCalendar
                    if let note = calendar.vacation(on: day)?.title ?? calendar.holiday(on: day)?.name ?? calendar.settings.shiftPlan.shift(on: day)?.name {
                        Text(verbatim: note).font(.caption).foregroundStyle(.tint)
                    }
                } else {
                    Text(verbatim: "KW \(day.isoWeek)").font(.headline)
                    Text(verbatim: "\(GermanText.dayMonth(day.startOfWeek)) – \(GermanText.dayMonth(day.startOfWeek.adding(6)))").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("Weiter", systemImage: "chevron.right") { day = day.adding(step) }
        }
        .labelStyle(.iconOnly).buttonStyle(.glass).padding(.horizontal).padding(.vertical, 6)
    }
}

/// Timeline mit Drag-and-drop in 5-Minuten-Schritten.
struct DayTimeline: View {
    let day: Day
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @ScaledMetric private var hourHeight: CGFloat = 64
    @State private var drag: (id: UUID, minutes: Int)?
    @State private var seriesMove: (event: PlannerEvent, start: TimeOfDay)?

    var body: some View {
        let events = model.events(on: day)
        let timed = events.filter { !$0.isAllDay }
        let allDay = events.filter(\.isAllDay)
        let flexible = model.openReminders.filter { $0.dueDay == day }
        let conflicts = PlannerLogic.conflicts(timed, buffer: model.settings.plannerBuffer)
        let columns = PlannerLogic.columns(timed)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(allDay) { e in
                        Button { model.router.sheet = .event(e) } label: {
                            Label(e.title, systemImage: e.symbol).font(.subheadline.weight(.medium)).padding(.horizontal, 12).padding(.vertical, 8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .strikethrough(e.completedDays.contains(day))
                                .background(model.color(for: e).opacity(0.18), in: .rect(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                        .contextMenu { menu(e) }
                    }
                    if !flexible.isEmpty {
                        VStack(alignment: .leading, spacing: 8) { ForEach(ReminderGrouping.sorted(flexible, by: .due)) { ReminderRow(reminder: $0) } }.card()
                    }
                    if !conflicts.isEmpty {
                        Label(model.settings.plannerBuffer > 0 ? "Einige Zeiten überschneiden sich oder unterschreiten deinen Puffer." : "Einige Zeiten überschneiden sich.", systemImage: "exclamationmark.triangle")
                            .font(.footnote).foregroundStyle(.orange)
                    }
                    grid(timed, conflicts: conflicts, columns: columns)
                }
                .padding(.horizontal).padding(.bottom, 90)
            }
            .onAppear { proxy.scrollTo(day == model.today ? max(TimeOfDay(.now).hour - 1, 0) : 6, anchor: .top) }
        }
        .confirmationDialog("Wiederkehrendes Ereignis verschieben", isPresented: Binding(get: { seriesMove != nil }, set: { if !$0 { seriesMove = nil } }), titleVisibility: .visible) {
            if let move = seriesMove {
                Button("Nur dieses") {
                    var (series, single) = move.event.detachingOccurrence(on: day)
                    single.start = move.start
                    model.save([series, single])
                }
                Button("Alle") {
                    var e = move.event
                    e.start = move.start
                    model.save(e)
                }
            }
            Button("Abbrechen", role: .cancel) {}
        }
    }

    private func grid(_ events: [PlannerEvent], conflicts: Set<UUID>, columns: [UUID: (column: Int, count: Int)]) -> some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(0..<24, id: \.self) { hour in
                    HStack(alignment: .top, spacing: 8) {
                        Text(verbatim: String(format: "%02d:00", hour)).font(.caption2).foregroundStyle(.secondary).monospacedDigit().frame(width: 40, alignment: .trailing).offset(y: -6)
                        Rectangle().fill(.quaternary).frame(height: 0.5)
                    }
                    .frame(height: hourHeight, alignment: .top).id(hour)
                    .accessibilityHidden(true)
                }
            }
            GeometryReader { geo in
                let width = geo.size.width - 52
                ForEach(events) { e in
                    let slot = columns[e.id] ?? (0, 1)
                    let minutes = drag?.id == e.id ? drag!.minutes : e.start.minutes
                    let columnWidth = width / CGFloat(slot.count)
                    EventBlock(event: e, startMinutes: minutes, day: day, hasConflict: conflicts.contains(e.id))
                        .frame(width: max(columnWidth - 4, 20), height: max(CGFloat(e.durationMinutes) / 60 * hourHeight - 2, 26))
                        .offset(x: 52 + CGFloat(slot.column) * columnWidth, y: CGFloat(minutes) / 60 * hourHeight)
                        .zIndex(drag?.id == e.id ? 1 : 0)
                        .onTapGesture { model.router.sheet = .event(e) }
                        .contextMenu { menu(e) }
                        .gesture(LongPressGesture(minimumDuration: 0.25).sequenced(before: DragGesture(minimumDistance: 4)).onChanged { value in
                            guard case .second(true, let g?) = value else { return }
                            let moved = Double(e.start.minutes) + g.translation.height / hourHeight * 60
                            let snapped = min(max(Int((moved / 5).rounded()) * 5, 0), 1435)
                            if drag?.minutes != snapped { Haptics.play(.selection) }
                            drag = (e.id, snapped)
                        }.onEnded { _ in
                            defer { drag = nil }
                            guard let drag, drag.minutes != e.start.minutes else { return }
                            let start = TimeOfDay(minutes: drag.minutes)
                            if e.recurrence.repeats { seriesMove = (e, start) } else {
                                var copy = e
                                copy.start = start
                                model.save(copy)
                            }
                        })
                        .accessibilityAdjustableAction { direction in
                            guard !e.recurrence.repeats else { return }
                            var copy = e
                            copy.start = TimeOfDay(minutes: e.start.minutes + (direction == .increment ? 15 : -15))
                            model.save(copy)
                        }
                }
                if day == model.today {
                    TimelineView(.everyMinute) { context in
                        let minutes = TimeOfDay(context.date).minutes
                        HStack(spacing: 0) {
                            Circle().fill(.red).frame(width: 9, height: 9)
                            Rectangle().fill(.red).frame(height: 1.5)
                        }
                        .padding(.leading, 44).offset(y: CGFloat(minutes) / 60 * hourHeight - 4.5)
                        .accessibilityLabel("Jetzt, \(TimeOfDay(minutes: minutes).text) Uhr")
                    }.allowsHitTesting(false)
                }
            }
        }
        .frame(height: hourHeight * 24)
    }

    @ViewBuilder
    private func menu(_ e: PlannerEvent) -> some View {
        let isDone = e.completedDays.contains(day)
        Button(isDone ? "Als offen markieren" : "Als erledigt markieren", systemImage: isDone ? "circle" : "checkmark.circle") {
            var copy = e
            if isDone { copy.completedDays.remove(day) } else { copy.completedDays.insert(day) }
            model.save(copy)
        }
        if !e.isAllDay, day == model.today, SessionActivityService.isAvailable {
            Button("Auf Sperrbildschirm zeigen", systemImage: "platter.filled.top.iphone") {
                SessionActivityService.showBlock(e, day: day, colorHex: e.colorHex ?? model.category(e.categoryID)?.colorHex ?? model.settings.appearance.accentHex)
            }
        }
        Button("Duplizieren", systemImage: "plus.square.on.square") {
            var copy = e
            copy.id = UUID()
            copy.externalID = nil
            model.router.sheet = .event(copy)
        }
        if e.recurrence.repeats {
            Button("Nur diesen Tag entfernen", systemImage: "calendar.badge.minus", role: .destructive) { model.save(e.detachingOccurrence(on: day).series) }
        }
        Button(e.recurrence.repeats ? "Ganze Serie löschen" : "Löschen", systemImage: "trash", role: .destructive) { model.delete(e) }
    }
}

private struct EventBlock: View {
    let event: PlannerEvent
    let startMinutes: Int
    let day: Day
    let hasConflict: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        let color = model.color(for: event)
        let end = TimeOfDay(minutes: (startMinutes + event.durationMinutes) % 1440)
        HStack(alignment: .top, spacing: 8) {
            Capsule().fill(color).frame(width: 4)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Image(systemName: event.symbol).font(.caption2)
                    Text(verbatim: event.title).font(.footnote.weight(.semibold)).strikethrough(event.completedDays.contains(day))
                    if hasConflict { Image(systemName: "exclamationmark.triangle.fill").font(.caption2).foregroundStyle(.orange) }
                }.lineLimit(1)
                if event.durationMinutes >= 40 {
                    Text(verbatim: "\(TimeOfDay(minutes: startMinutes).text)–\(end.text)").font(.caption2).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            Spacer(minLength: 0)
        }
        .padding(5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(color.opacity(event.style == .pause ? 0.1 : 0.2), in: .rect(cornerRadius: 10))
        .background(Color(.systemBackground).opacity(0.7), in: .rect(cornerRadius: 10))
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(event.title), \(TimeOfDay(minutes: startMinutes).text) bis \(end.text)\(hasConflict ? ", Überschneidung" : "")")
        .accessibilityAddTraits(.isButton)
    }
}

struct WeekView: View {
    @Binding var day: Day
    let onSelect: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(0..<7, id: \.self) { offset in
                    let d = day.startOfWeek.adding(offset)
                    let events = model.events(on: d)
                    let reminders = model.openReminders.filter { $0.dueDay == d }
                    let calendar = model.workCalendar
                    Button { day = d; onSelect() } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(verbatim: "\(GermanText.weekday(d.weekday)), \(GermanText.dayMonth(d))").font(.headline).foregroundStyle(d == model.today ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                                Spacer()
                                if let note = calendar.vacation(on: d)?.title ?? calendar.holiday(on: d)?.name ?? calendar.settings.shiftPlan.shift(on: d)?.name {
                                    Text(verbatim: note).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            if events.isEmpty && reminders.isEmpty { Text("Frei").font(.subheadline).foregroundStyle(.tertiary) }
                            ForEach(events.prefix(6)) { e in
                                HStack(spacing: 8) {
                                    Circle().fill(model.color(for: e)).frame(width: 8, height: 8)
                                    Text(verbatim: e.isAllDay ? "Ganztägig" : e.start.text).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                                    Text(verbatim: e.title).font(.subheadline).lineLimit(1)
                                }
                            }
                            if events.count > 6 { Text(verbatim: "+ \(events.count - 6) weitere").font(.caption).foregroundStyle(.secondary) }
                            if !reminders.isEmpty { Label(reminders.count == 1 ? "1 Aufgabe" : "\(reminders.count) Aufgaben", systemImage: "checklist").font(.caption).foregroundStyle(.secondary) }
                        }.card()
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal).padding(.bottom, 90)
        }
    }
}

struct MonthView: View {
    @Binding var day: Day
    let onSelect: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        let first = day.firstOfMonth
        let start = first.startOfWeek
        let weeks = (start.days(until: first) + first.daysInMonth + 6) / 7
        let calendar = model.workCalendar
        ScrollView {
            VStack(spacing: 12) {
                HStack {
                    Button("Voriger Monat", systemImage: "chevron.left") { day = day.firstOfMonth.addingMonths(-1) }
                    Spacer()
                    Text(verbatim: "\(GermanText.months[day.month - 1]) \(String(day.year))").font(.headline)
                    Spacer()
                    Button("Nächster Monat", systemImage: "chevron.right") { day = day.firstOfMonth.addingMonths(1) }
                }.labelStyle(.iconOnly).buttonStyle(.glass)
                VStack(spacing: 6) {
                    HStack { ForEach(1...7, id: \.self) { Text(verbatim: GermanText.shortWeekday($0)).font(.caption.weight(.semibold)).foregroundStyle(.secondary).frame(maxWidth: .infinity) } }
                    ForEach(0..<weeks, id: \.self) { week in
                        HStack(spacing: 2) { ForEach(0..<7, id: \.self) { cell(start.adding(week * 7 + $0), month: day.month, calendar: calendar) } }
                    }
                }.card()
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: GermanText.long(day)).font(.headline)
                    if let reason = calendar.vacation(on: day)?.title ?? calendar.holiday(on: day)?.name { Label(reason, systemImage: "sun.max").font(.subheadline).foregroundStyle(.tint) }
                    let events = model.events(on: day)
                    if events.isEmpty { Text("Nichts geplant").font(.subheadline).foregroundStyle(.secondary) }
                    ForEach(events) { e in Text(verbatim: "\(e.timeText)  \(e.title)").font(.subheadline) }
                    Button("Tag öffnen", action: onSelect).buttonStyle(.glass)
                }.card()
            }.padding(.horizontal).padding(.bottom, 90)
        }
    }

    private func cell(_ d: Day, month: Int, calendar: WorkCalendar) -> some View {
        let events = model.events(on: d)
        let isFree = calendar.holiday(on: d) != nil || calendar.vacation(on: d) != nil
        return Button { day = d } label: {
            VStack(spacing: 3) {
                Text(verbatim: "\(d.day)").font(.callout.weight(d == model.today ? .bold : .regular)).monospacedDigit()
                    .foregroundStyle(d == model.today ? AnyShapeStyle(.tint) : isFree ? AnyShapeStyle(.orange) : AnyShapeStyle(.primary))
                HStack(spacing: 2) { ForEach(events.prefix(3)) { Circle().fill(model.color(for: $0)).frame(width: 5, height: 5) } }.frame(height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(d == day ? AnyShapeStyle(.tint.opacity(0.18)) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 10))
            .opacity(d.month == month ? 1 : 0.35)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(GermanText.long(d)), \(events.count) Termine")
    }
}

struct UpcomingView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let days = (0..<60).map { model.today.adding($0) }.map { ($0, model.events(on: $0)) }.filter { !$0.1.isEmpty }
        if days.isEmpty {
            EmptyHint(title: "Nichts geplant", symbol: "calendar", text: "In den nächsten 60 Tagen gibt es keine Termine.").frame(maxHeight: .infinity)
        } else {
            List {
                ForEach(days, id: \.0) { day, events in
                    Section(GermanText.relative(day, today: model.today)) {
                        ForEach(events) { e in
                            Button { model.router.sheet = .event(e) } label: {
                                HStack(spacing: 12) {
                                    SymbolBadge(symbol: e.symbol, color: model.color(for: e))
                                    VStack(alignment: .leading) {
                                        Text(verbatim: e.title)
                                        Text(verbatim: e.timeText).font(.footnote).foregroundStyle(.secondary)
                                    }
                                }
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }.scrollContentBackground(.hidden).contentMargins(.bottom, 80)
        }
    }
}
