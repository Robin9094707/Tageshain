import SwiftUI
import TageshainCore

/// Einstieg ins Therapiemodul mit Hinweis und optionalem Schutz.
struct TherapyHomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            if !model.settings.therapyIntroSeen {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        SymbolBadge(symbol: "person.2.fill", color: theme.accent)
                        Text("Deine Therapieplanung").font(.largeTitle.bold())
                        Text("Hier kannst du Termine, Zeitabschnitte und Notizen festhalten. Alle Angaben sind freiwillig und bleiben auf deinem Gerät.")
                        Text("Tageshain ersetzt keine medizinische Beratung, Therapie oder professionelle Behandlung. Die App bewertet deine Einträge nicht. In einem Notfall wähle bitte 112.").font(.callout).card()
                        Button { model.updateSettings { $0.therapyIntroSeen = true } } label: { Text("Verstanden").frame(maxWidth: .infinity) }.buttonStyle(.glassProminent).controlSize(.large)
                    }.padding()
                }
            } else if model.settings.locksTherapy && !model.lock.isTherapyUnlocked {
                ContentUnavailableView { Label("Geschützter Bereich", systemImage: "lock.fill") } actions: {
                    Button("Entsperren") { unlock() }.buttonStyle(.glassProminent)
                }.task { unlock() }
            } else { TherapyListView() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).themedBackground()
        .navigationTitle("Therapie").navigationBarTitleDisplayMode(.inline)
    }

    private func unlock() {
        Task { if await model.lock.authenticate(reason: "Therapiebereich öffnen") { model.lock.isTherapyUnlocked = true } }
    }
}

private struct TherapyListView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: TherapySession?
    @State private var running: TherapySession?

    var body: some View {
        let today = model.today
        let calendar = model.workCalendar
        let upcoming = model.sessions.compactMap { s in s.nextDay(from: today, calendar: calendar).map { (session: s, day: $0) } }.sorted { ($0.day, $0.session.start) < ($1.day, $1.session.start) }
        let past = model.sessions.filter { $0.nextDay(from: today, calendar: calendar) == nil }.sorted { $0.day > $1.day }
        List {
            if let active = model.sessions.first(where: { $0.run != nil }) {
                Section { Button("Laufende Stunde öffnen", systemImage: "play.circle.fill") { running = active }.font(.headline) }
            }
            Section("Kommend") {
                if upcoming.isEmpty { Text("Noch kein Termin geplant").foregroundStyle(.secondary) }
                ForEach(upcoming, id: \.session.id) { item in
                    NavigationLink { TherapyDetailView(sessionID: item.session.id) } label: { row(item.session, item.day) }
                        .swipeActions {
                            Button("Löschen", systemImage: "trash", role: .destructive) { model.delete(item.session) }
                            Button("Bearbeiten", systemImage: "pencil") { editing = item.session }.tint(.blue)
                        }
                }
            }
            if !past.isEmpty {
                Section("Vergangen") {
                    ForEach(past) { s in NavigationLink { TherapyDetailView(sessionID: s.id) } label: { row(s, s.day) } }
                        .onDelete { offsets in model.delete(offsets.map { past[$0] }) }
                }
            }
            if model.settings.moodEnabled { Section { NavigationLink { MoodView() } label: { Label("Stimmungstagebuch", systemImage: "book.closed") } } }
        }
        .scrollContentBackground(.hidden).contentMargins(.bottom, 80)
        .overlay(alignment: .bottomTrailing) { FloatingAddButton(label: "Therapietermin hinzufügen") { var s = TherapySession(); s.day = today; editing = s } }
        .sheet(item: $editing) { TherapyEditor(session: $0) }
        .fullScreenCover(item: $running) { TherapyLiveView(sessionID: $0.id) }
    }

    private func row(_ s: TherapySession, _ day: Day) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: s.title).font(.headline)
            Text(verbatim: "\(GermanText.relative(day, today: model.today)) · \(s.timeText)").font(.subheadline).foregroundStyle(.secondary)
            if s.recurrence.repeats { Label(s.recurrence.summary(start: s.day), systemImage: "repeat").font(.caption).foregroundStyle(.secondary) }
        }
    }
}

struct TherapyDetailView: View {
    let sessionID: UUID
    @Environment(AppModel.self) private var model
    @State private var isEditing = false
    @State private var isPlanning = false
    @State private var isLive = false

    var body: some View {
        if let s = model.sessions.first(where: { $0.id == sessionID }) {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: s.title).font(.title2.bold())
                        Text(verbatim: "\(GermanText.long(s.nextDay(from: model.today, calendar: model.workCalendar) ?? s.day)), \(s.timeText)").foregroundStyle(.secondary)
                        let place = [s.place.title, s.facility, s.placeName, s.address].filter { !$0.isEmpty }.joined(separator: " · ")
                        Label(place, systemImage: "mappin.and.ellipse").font(.subheadline)
                        if !s.therapist.isEmpty { Label(s.therapist, systemImage: "person").font(.subheadline) }
                    }.card()
                    VStack(spacing: 14) {
                        let plan = model.therapyPlan(for: s)
                        TherapyRing(segments: .constant(plan), duration: s.durationMinutes, start: s.start, isInteractive: false).frame(maxWidth: 320)
                        TherapyLegend(segments: plan, start: s.start)
                        HStack {
                            Button("Zeit einteilen", systemImage: "chart.pie") { isPlanning = true }.buttonStyle(.glass)
                            Button(s.run == nil ? "Stunde starten" : "Öffnen", systemImage: "play.fill") { if s.run == nil { model.startTherapy(s) }; isLive = true }.buttonStyle(.glassProminent)
                        }
                    }.frame(maxWidth: .infinity).card()
                    note("Vorbereitung", s.preparation)
                    note("Themen", s.topics)
                    note("Persönliche Ziele", s.goals)
                    note("Notizen", s.notes)
                    note("Nachbereitung", s.followUp)
                    if !s.tasks.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            CardHeader(title: "Bis zum nächsten Termin", symbol: "checklist")
                            ForEach(s.tasks) { task in
                                Button { var c = s; if let i = c.tasks.firstIndex(where: { $0.id == task.id }) { c.tasks[i].isDone.toggle() }; model.save(c) } label: {
                                    Label(task.title, systemImage: task.isDone ? "checkmark.circle.fill" : "circle").strikethrough(task.isDone)
                                }.buttonStyle(.plain)
                            }
                        }.card()
                    }
                }.padding()
            }
            .themedBackground().navigationTitle("Termin").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem { Button("Bearbeiten") { isEditing = true } } }
            .sheet(isPresented: $isEditing) { TherapyEditor(session: s) }
            .sheet(isPresented: $isPlanning) { SegmentPlanner(session: s) }
            .fullScreenCover(isPresented: $isLive) { TherapyLiveView(sessionID: sessionID) }
        } else { ContentUnavailableView("Termin nicht gefunden", systemImage: "calendar") }
    }

    @ViewBuilder
    private func note(_ title: String, _ text: String) -> some View {
        if !text.isEmpty {
            VStack(alignment: .leading, spacing: 8) { CardHeader(title: title, symbol: "text.alignleft"); Text(verbatim: text) }.card()
        }
    }
}

struct TherapyEditor: View {
    @State var session: TherapySession
    @Environment(AppModel.self) private var model
    @State private var newTask = ""
    @State private var showsAll = false

    var body: some View {
        EditorFrame(title: "Therapietermin", onSave: save) {
            Section {
                TextField("Titel", text: $session.title).accessibilityIdentifier("title")
                DayField(title: "Datum", day: $session.day)
                TimeField(title: "Beginn", time: $session.start)
                DurationStepper(title: "Dauer", minutes: $session.durationMinutes, range: 5...480)
                RecurrenceEditor(rule: $session.recurrence, start: session.day)
                LeadTimePicker(minutes: $session.leadMinutes, atStart: "Zu Beginn")
            }
            if model.settings.simpleMode && !showsAll { MoreOptionsButton(showsAll: $showsAll) } else {
            Section("Ort (freiwillig)") {
                Picker("Art", selection: $session.place) { ForEach(TherapySession.Place.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } }
                TextField("Therapeutin oder Therapeut", text: $session.therapist)
                TextField("Einrichtung", text: $session.facility)
                TextField("Ortsname", text: $session.placeName)
                TextField("Adresse", text: $session.address, axis: .vertical)
            }
            Section("Vor dem Termin (freiwillig)") {
                TextField("Vorbereitung", text: $session.preparation, axis: .vertical)
                TextField("Themen", text: $session.topics, axis: .vertical)
                TextField("Persönliche Ziele", text: $session.goals, axis: .vertical)
            }
            Section("Notizen (freiwillig)") {
                TextField("Gesprächsnotizen und Gedanken", text: $session.notes, axis: .vertical).lineLimit(3...12)
                TextField("Nachbereitung", text: $session.followUp, axis: .vertical).lineLimit(2...10)
            }
            Section("Aufgaben bis zum nächsten Termin") {
                ForEach($session.tasks) { $task in TextField("Aufgabe", text: $task.title) }.onDelete { session.tasks.remove(atOffsets: $0) }
                HStack {
                    TextField("Neue Aufgabe", text: $newTask).onSubmit(addTask)
                    Button("Hinzufügen", systemImage: "plus.circle.fill", action: addTask).labelStyle(.iconOnly).disabled(newTask.isEmpty)
                }
            }
            }
        }
    }

    private func addTask() {
        guard !newTask.isEmpty else { return }
        session.tasks.append(TherapyTask(title: newTask))
        newTask = ""
    }

    private func save() {
        addTask()
        if session.title.trimmingCharacters(in: .whitespaces).isEmpty { session.title = "Therapie" }
        model.saveTherapy(session)
        if !session.leadMinutes.isEmpty { Task { await model.notifications.requestAuthorization(); model.scheduleSync() } }
    }
}

// MARK: Kreisplaner

struct SegmentPlanner: View {
    @State var session: TherapySession
    @Environment(AppModel.self) private var model
    @State private var selected: UUID?
    @State private var templateName = ""
    @State private var appliesToAll = true
    @State private var didLoad = false
    /// Verhältnis vor der ersten Änderung der Dauer, damit mehrfaches Ändern nichts verfälscht.
    @State private var original: (segments: [TherapySegment], duration: Int, result: [TherapySegment])?

    /// Füllen die Abschnitte die Stunde genau aus, wachsen und schrumpfen sie mit der Gesamtdauer.
    private var durationBinding: Binding<Int> {
        Binding(get: { session.durationMinutes }, set: { new in
            if TherapyLayout.free(session.segments, duration: session.durationMinutes) == 0 {
                if original?.result != session.segments { original = (session.segments, session.durationMinutes, []) }
                if let o = original {
                    session.segments = TherapyLayout.fitted(o.segments, from: o.duration, to: new)
                    original?.result = session.segments
                }
            }
            session.durationMinutes = new
        })
    }

    var body: some View {
        let free = TherapyLayout.free(session.segments, duration: session.durationMinutes)
        EditorFrame(title: "Zeit einteilen", onSave: { model.saveTherapyPlan(session, forAll: appliesToAll) }) {
            Section {
                TherapyRing(segments: $session.segments, duration: session.durationMinutes, start: session.start, selection: $selected).frame(maxWidth: 340).frame(maxWidth: .infinity)
                if free < 0 { Label("Deine Abschnitte sind \(-free) Min. länger als die Stunde. Es wird nichts automatisch gekürzt.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange) } else if free > 0 { Label("\(free) Min. freie Zeit", systemImage: "circle.dotted").foregroundStyle(.secondary) }
                DurationStepper(title: "Gesamtdauer", minutes: durationBinding, range: 5...480)
            } footer: { Text("Ziehe die weißen Griffe, um Grenzen zu verschieben. Tippe auf einen Abschnitt, um seine Zeiten zu sehen.") }
            Section { Toggle("Für alle Therapien übernehmen", isOn: $appliesToAll) } footer: {
                Text(appliesToAll ? "Gilt für neue und kommende Termine und wird an deren Dauer angepasst. Termine mit eigener Einteilung bleiben unverändert." : "Diese Einteilung gilt nur für diesen Termin.")
            }
            Section("Abschnitte") {
                let offsets = TherapyLayout.offsets(session.segments)
                ForEach(Array(session.segments.enumerated()), id: \.element.id) { i, s in
                    NavigationLink { SegmentEditor(segment: binding(s.id)) } label: {
                        HStack {
                            SymbolBadge(symbol: s.symbol, color: Color(hex: s.colorHex))
                            VStack(alignment: .leading) {
                                Text(verbatim: s.name).fontWeight(selected == s.id ? .bold : .regular)
                                Text(verbatim: "\(clock(offsets[i].start))–\(clock(offsets[i].end))" + (s.signal == .none ? "" : " · \(s.signal.title)")).font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(verbatim: "\(s.minutes) Min.").monospacedDigit()
                        }
                    }
                    .swipeActions(edge: .leading) { Button("Duplizieren", systemImage: "plus.square.on.square") { var c = s; c.id = UUID(); session.segments.insert(c, at: i + 1) }.tint(.blue) }
                }
                .onDelete { session.segments.remove(atOffsets: $0) }
                .onMove { session.segments.move(fromOffsets: $0, toOffset: $1) }
                Button("Abschnitt hinzufügen", systemImage: "plus") {
                    let color = TherapyLayout.palette[session.segments.count % TherapyLayout.palette.count]
                    session.segments.append(TherapySegment(name: "Abschnitt \(session.segments.count + 1)", minutes: free > 0 ? min(free, 15) : 10, colorHex: color))
                }
            }
            if !session.segments.isEmpty {
                Section("Zeit verteilen") {
                    Button("Anteilig auf \(session.durationMinutes) Min. anpassen") { session.segments = TherapyLayout.distributed(session.segments, duration: session.durationMinutes) }
                    Button("Gleichmäßig verteilen") { session.segments = TherapyLayout.distributed(session.segments, duration: session.durationMinutes, evenly: true) }
                }
            }
            Section("Vorlagen") {
                ForEach(TherapyLayout.examples + model.therapyTemplates) { t in
                    Button {
                        session.durationMinutes = t.durationMinutes
                        session.segments = t.segments.map { var s = $0; s.id = UUID(); return s }
                    } label: { LabeledContent(t.name, value: "\(t.durationMinutes) Min.") }
                    .swipeActions { if model.therapyTemplates.contains(t) { Button("Löschen", systemImage: "trash", role: .destructive) { model.delete(t) } } }
                }
                HStack {
                    TextField("Als Vorlage speichern", text: $templateName)
                    Button("Speichern") { model.save(TherapyTemplate(name: templateName, durationMinutes: session.durationMinutes, segments: session.segments)); templateName = "" }.disabled(templateName.isEmpty || session.segments.isEmpty)
                }
            }
        }
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            appliesToAll = model.settings.therapyPlanSegments.isEmpty || model.followsTherapyPlan(session)
            session.segments = model.therapyPlan(for: session)
        }
    }

    private func clock(_ offset: Int) -> String { TimeOfDay(minutes: (session.start.minutes + offset) % 1440).text }

    private func binding(_ id: UUID) -> Binding<TherapySegment> {
        Binding(get: { session.segments.first { $0.id == id } ?? TherapySegment() }, set: { new in if let i = session.segments.firstIndex(where: { $0.id == id }) { session.segments[i] = new } })
    }
}

private struct SegmentEditor: View {
    @Binding var segment: TherapySegment
    var body: some View {
        Form {
            TextField("Name", text: $segment.name)
            Stepper("\(segment.minutes) Minuten", value: $segment.minutes, in: 1...480)
            ColorField(title: "Farbe", hex: $segment.colorHex)
            SymbolField(symbol: $segment.symbol)
            Section { Picker("Signal am Ende", selection: $segment.signal) { ForEach(TherapySegment.Signal.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) } } } footer: {
                if segment.signal == .alarm { Text("Der Wecker ist laut und klingelt auch im Fokus.") } else if segment.signal == .haptic { Text("iOS erlaubt Vibration nur, solange Tageshain geöffnet ist.") }
            }
            TextField("Notizen", text: $segment.notes, axis: .vertical).lineLimit(3...8)
        }.themedForm().navigationTitle("Abschnitt")
    }
}

// MARK: Live-Modus

struct TherapyLiveView: View {
    let sessionID: UUID
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var confirmsEnd = false

    var body: some View {
        NavigationStack {
            Group {
                if let run = model.sessions.first(where: { $0.id == sessionID })?.run {
                    TimelineView(.periodic(from: .now, by: 1)) { context in content(run, now: context.date) }
                } else { ContentUnavailableView { Label("Stunde beendet", systemImage: "checkmark.circle") } actions: { Button("Schließen") { dismiss() }.buttonStyle(.glassProminent) } }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).themedBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "chevron.down") { dismiss() } }
                ToolbarItem(placement: .destructiveAction) { Button("Beenden") { confirmsEnd = true } }
            }
            .confirmationDialog("Stunde jetzt beenden?", isPresented: $confirmsEnd, titleVisibility: .visible) { Button("Beenden", role: .destructive) { end() } }
        }
    }

    private func content(_ run: TherapyRun, now: Date) -> some View {
        let p = run.position(now: now)
        let segment = run.segments[p.index]
        let finished = run.isFinished(now: now)
        return ScrollView {
            VStack(spacing: 22) {
                TherapyRing(segments: .constant(run.segments), duration: 1, isInteractive: false, lengths: run.lengths.map { $0 / 60 }, progress: p.totalElapsed / 60)
                    .frame(maxWidth: 330)
                    .overlay {
                        VStack(spacing: 4) {
                            Text(verbatim: finished ? "Fertig" : TimeText.clock(p.segmentRemaining)).font(.system(size: 46, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                            Text(run.pausedAt == nil ? "im Abschnitt" : "Pausiert").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                VStack(spacing: 4) {
                    Text(verbatim: segment.name).font(.title.bold()).multilineTextAlignment(.center)
                    if p.index + 1 < run.segments.count { Text(verbatim: "Danach: \(run.segments[p.index + 1].name)").foregroundStyle(.secondary) }
                    if !segment.notes.isEmpty { Text(verbatim: segment.notes).font(.callout).multilineTextAlignment(.center).padding(.top, 4) }
                }
                VStack(spacing: 10) {
                    ProgressView(value: min(p.segmentElapsed, max(p.segmentElapsed + p.segmentRemaining, 1)), total: max(p.segmentElapsed + p.segmentRemaining, 1)) { Text("Abschnitt").font(.caption) }.tint(Color(hex: segment.colorHex))
                    ProgressView(value: p.totalElapsed, total: max(run.total, 1)) { Text("Gesamte Stunde").font(.caption) }.tint(theme.accent)
                    LabeledContent("Gesamt verbleibend", value: TimeText.clock(p.totalRemaining)).monospacedDigit()
                    LabeledContent("Geplantes Ende", value: "\(TimeOfDay(run.endDate(now: now)).text) Uhr")
                }.card()
                if finished { Button("Stunde abschließen", action: end).buttonStyle(.glassProminent).controlSize(.large) } else {
                    VStack(spacing: 14) {
                        HStack(spacing: 20) {
                            Button("Vorheriger Abschnitt", systemImage: "backward.fill") { change { $0.back(now: .now) } }
                            Button(run.pausedAt == nil ? "Pause" : "Weiter", systemImage: run.pausedAt == nil ? "pause.fill" : "play.fill") { change { r in if r.pausedAt == nil { r.pause(now: .now) } else { r.resume(now: .now) } } }.font(.title2)
                            Button("Nächster Abschnitt", systemImage: "forward.fill") { change { $0.skip(now: .now) } }.disabled(p.index == run.segments.count - 1)
                        }.labelStyle(.iconOnly)
                        HStack(spacing: 20) {
                            Button("−1 Min.") { change { $0.adjust(minutes: -1, now: .now) } }
                            Button("+1 Min.") { change { $0.adjust(minutes: 1, now: .now) } }
                        }.lineLimit(1).monospacedDigit()
                    }.buttonStyle(.glass).controlSize(.large)
                }
            }.padding()
        }
        .onChange(of: p.index) { old, new in
            if new > old, run.segments[old].signal == .haptic { Haptics.play(.success) }
            Task { await SessionActivityService.refresh(model) }
        }
    }

    private func change(_ body: @escaping (inout TherapyRun) -> Void) {
        Haptics.play(.selection)
        model.updateRun(sessionID) { s in if var r = s.run { body(&r); s.run = r } }
    }

    private func end() { model.updateRun(sessionID) { $0.run = nil }; dismiss() }
}

struct MoodView: View {
    @Environment(AppModel.self) private var model
    @State private var level = 3
    @State private var text = ""
    static let faces = ["cloud.rain.fill", "cloud.fill", "cloud.sun.fill", "sun.min.fill", "sun.max.fill"]
    static let names = ["Sehr trüb", "Trüb", "Durchwachsen", "Heiter", "Sehr heiter"]

    var body: some View {
        Form {
            Section("Heute") {
                Picker("Stimmung", selection: $level) { ForEach(1...5, id: \.self) { Label(Self.names[$0 - 1], systemImage: Self.faces[$0 - 1]).tag($0) } }
                TextField("Gedanken (freiwillig)", text: $text, axis: .vertical).lineLimit(2...8)
                Button("Eintragen") { var m = model.moods.first { $0.day == model.today } ?? MoodEntry(); m.day = model.today; m.level = level; m.text = text; model.save(m) }
            }
            Section("Einträge") {
                let entries = model.moods.sorted { $0.day > $1.day }
                ForEach(entries) { m in
                    HStack(alignment: .top) {
                        Image(systemName: Self.faces[min(max(m.level, 1), 5) - 1]).foregroundStyle(.tint)
                        VStack(alignment: .leading) { Text(verbatim: GermanText.relative(m.day, today: model.today)); if !m.text.isEmpty { Text(verbatim: m.text).font(.subheadline).foregroundStyle(.secondary) } }
                    }
                }.onDelete { offsets in model.delete(offsets.map { entries[$0] }) }
            }
        }
        .themedForm().navigationTitle("Stimmungstagebuch")
        .onAppear { if let m = model.moods.first(where: { $0.day == model.today }) { level = m.level; text = m.text } }
    }
}
