import SwiftUI
import TageshainCore

enum TimeText {
    static func clock(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded(.up))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%02d:%02d", s / 60, s % 60)
    }

    static func precise(_ seconds: TimeInterval) -> String {
        let c = Int((seconds * 100).rounded(.down))
        let base = String(format: "%02d:%02d,%02d", c / 6000 % 60, c / 100 % 60, c % 100)
        return c >= 360_000 ? "\(c / 360_000):" + base : base
    }
}

/// Von iOS gezeichneter Countdown – kein eigener Taktgeber nötig.
struct TimerCountdown: View {
    let timer: TimerItem
    var body: some View {
        Group {
            if timer.phase == .running, let end = timer.endDate, end > .now {
                Text(timerInterval: Date.now...end, countsDown: true)
            } else { Text(verbatim: TimeText.clock(timer.remaining(now: .now))) }
        }.monospacedDigit().multilineTextAlignment(.trailing)
    }
}

struct TimerListView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    private var active: [TimerItem] { model.timers.filter { !$0.isTemplate && $0.phase != .finished } }
    private var finished: [TimerItem] { model.timers.filter { !$0.isTemplate && $0.phase == .finished }.sorted { ($0.finishedAt ?? .distantPast) > ($1.finishedAt ?? .distantPast) } }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: theme.spacing) {
                ForEach(active) { TimerCard(timer: $0) }
                CardHeader(title: "Schnellstart", symbol: "bolt.fill").padding(.top, 4)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    ForEach(model.timers.filter(\.isTemplate) + TimerItem.presets) { preset in
                        Button {
                            var t = preset
                            t.isTemplate = true
                            model.startTimer(t)
                        } label: {
                            HStack(spacing: 10) {
                                SymbolBadge(symbol: preset.symbol, color: Color(hex: preset.colorHex))
                                VStack(alignment: .leading) {
                                    Text(verbatim: preset.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                    Text(verbatim: GermanText.duration(minutes: Int(preset.duration / 60))).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(12).background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 18)).contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityHint("Startet den Timer")
                        .contextMenu { if preset.isTemplate { Button("Vorlage löschen", systemImage: "trash", role: .destructive) { model.delete(preset) } } }
                    }
                }
                if !finished.isEmpty {
                    HStack {
                        CardHeader(title: model.settings.keepsTimerHistory ? "Verlauf" : "Abgelaufen", symbol: "checkmark.circle")
                        Spacer()
                        Button("Leeren") { model.delete(finished) }.font(.subheadline)
                    }
                    ForEach(finished.prefix(20)) { t in
                        HStack {
                            Text(verbatim: t.name)
                            if let end = t.finishedAt { Text(end, format: .dateTime.day().month().hour().minute()).font(.footnote).foregroundStyle(.secondary) }
                            Spacer()
                            Button("Erneut starten", systemImage: "arrow.clockwise") { model.startTimer(t) }.labelStyle(.iconOnly).buttonStyle(.glass)
                        }.card()
                    }
                }
            }.padding(.horizontal).padding(.bottom, 90)
        }
        .animation(theme.animation, value: active.map(\.id))
        .task(id: active.compactMap(\.endDate).min()) {
            // Genau einmal zum nächsten Ablauf aktualisieren, statt sekündlich abzufragen.
            guard let next = active.compactMap(\.endDate).min() else { return }
            try? await Task.sleep(for: .seconds(max(0, next.timeIntervalSinceNow) + 0.3))
            if !Task.isCancelled { await model.syncNow(); Haptics.play(.success) }
        }
    }
}

private struct TimerCard: View {
    let timer: TimerItem
    @Environment(AppModel.self) private var model

    var body: some View {
        let color = Color(hex: timer.colorHex)
        VStack(spacing: 14) {
            HStack {
                SymbolBadge(symbol: timer.symbol, color: color)
                VStack(alignment: .leading) {
                    Text(verbatim: timer.name).font(.headline)
                    if timer.repeats { Label("Wiederholt sich", systemImage: "repeat").font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                TimerCountdown(timer: timer).font(.system(.largeTitle, design: .rounded, weight: .semibold))
            }
            if timer.phase == .running, let end = timer.endDate, timer.duration > 0 {
                ProgressView(timerInterval: min(end.addingTimeInterval(-timer.duration), .now)...end, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }.tint(color)
            }
            HStack {
                switch timer.phase {
                case .running: Button("Pause", systemImage: "pause.fill") { model.pauseTimer(timer) }
                case .paused: Button("Weiter", systemImage: "play.fill") { model.resumeTimer(timer) }
                default: Button("Start", systemImage: "play.fill") { model.startTimer(timer) }
                }
                Button("+1 Min.") { model.addTime(60, to: timer) }
                Button("+5 Min.") { model.addTime(300, to: timer) }
                Spacer(minLength: 0)
                Menu("Mehr", systemImage: "ellipsis") {
                    Button("Zurücksetzen", systemImage: "arrow.counterclockwise") { model.resetTimer(timer) }
                    Button(timer.repeats ? "Nicht wiederholen" : "Wiederholen", systemImage: "repeat") { var t = timer; t.repeats.toggle(); model.save(t) }
                    Button("Timer abbrechen", systemImage: "xmark", role: .destructive) { model.removeTimer(timer) }
                }.labelStyle(.iconOnly)
            }.buttonStyle(.glass).font(.subheadline)
        }.card()
    }
}

struct TimerEditor: View {
    @Environment(AppModel.self) private var model
    @State private var timer = TimerItem(name: "Timer", duration: 600)
    @State private var hours = 0
    @State private var minutes = 10
    @State private var seconds = 0
    @State private var savesTemplate = false

    var body: some View {
        let duration = hours * 3600 + minutes * 60 + seconds
        EditorFrame(title: "Neuer Timer", canSave: duration > 0, onSave: {
            timer.duration = Double(duration)
            if timer.name.trimmingCharacters(in: .whitespaces).isEmpty { timer.name = "Timer" }
            if savesTemplate {
                var t = timer
                t.id = UUID()
                t.isTemplate = true
                t.repeats = false
                model.save(t)
            }
            model.startTimer(timer)
        }) {
            Section {
                HStack(spacing: 0) {
                    wheel("Std.", $hours, 24)
                    wheel("Min.", $minutes, 60)
                    wheel("Sek.", $seconds, 60)
                }.frame(height: 150)
            }
            Section {
                TextField("Name", text: $timer.name)
                Toggle("Automatisch wiederholen", isOn: $timer.repeats)
                Toggle("Als Vorlage speichern", isOn: $savesTemplate)
            } footer: { if timer.repeats { Text("Der nächste Durchlauf beginnt, sobald Tageshain wieder geöffnet oder von iOS aktualisiert wird.") } }
            Section("Darstellung") {
                SymbolField(symbol: $timer.symbol)
                ColorField(title: "Farbe", hex: $timer.colorHex)
            }
        }
    }

    private func wheel(_ unit: String, _ value: Binding<Int>, _ count: Int) -> some View {
        Picker(unit, selection: value) { ForEach(0..<count, id: \.self) { Text(verbatim: "\($0) \(unit)").tag($0) } }.pickerStyle(.wheel)
    }
}

struct StopwatchView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let watch = model.settings.stopwatch
        ScrollView {
            VStack(spacing: 24) {
                TimelineView(.animation(minimumInterval: 0.03, paused: !watch.isRunning)) { context in
                    VStack(spacing: 6) {
                        Text(verbatim: TimeText.precise(watch.elapsed(now: context.date))).font(.system(size: 60, weight: .light, design: .rounded)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                        if !watch.laps.isEmpty { Text(verbatim: "Runde \(watch.laps.count + 1): \(TimeText.precise(watch.elapsed(now: context.date) - (watch.laps.last ?? 0)))").monospacedDigit().foregroundStyle(.secondary) }
                    }
                }.padding(.top, 40)
                HStack(spacing: 20) {
                    if watch.isRunning {
                        Button("Runde", systemImage: "flag") { change { $0.lap(now: .now) } }.buttonStyle(.glass)
                        Button("Stopp", systemImage: "stop.fill") { change { $0.stop(now: .now) } }.buttonStyle(.glassProminent).tint(.red)
                    } else {
                        Button("Zurücksetzen", systemImage: "arrow.counterclockwise") { change { $0.reset() } }.buttonStyle(.glass).disabled(watch.elapsed(now: .now) == 0)
                        Button(watch.accumulated > 0 ? "Weiter" : "Start", systemImage: "play.fill") { change { $0.start(now: .now) } }.buttonStyle(.glassProminent)
                    }
                }.controlSize(.large)
                if !watch.laps.isEmpty {
                    VStack(spacing: 10) {
                        let durations = watch.lapDurations
                        ForEach(durations.indices.reversed(), id: \.self) { i in
                            HStack {
                                Text(verbatim: "Runde \(i + 1)")
                                Spacer()
                                Text(verbatim: TimeText.precise(durations[i])).foregroundStyle(durations.count > 1 && durations[i] == durations.min() ? AnyShapeStyle(.green) : AnyShapeStyle(.primary))
                                Text(verbatim: TimeText.precise(watch.laps[i])).foregroundStyle(.secondary).frame(minWidth: 90, alignment: .trailing)
                            }.monospacedDigit()
                        }
                    }.card()
                }
            }.padding()
        }
    }

    private func change(_ body: (inout Stopwatch) -> Void) {
        Haptics.play(.selection)
        model.updateSettings { body(&$0.stopwatch) }
    }
}
