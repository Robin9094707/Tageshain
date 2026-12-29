import ActivityKit
import AlarmKit
import AppIntents
import SwiftUI
import TageshainCore
import WidgetKit

private func clock(_ s: TimeInterval) -> String { let v = Int(s.rounded(.up)); return v >= 3600 ? String(format: "%d:%02d:%02d", v / 3600, v / 60 % 60, v % 60) : String(format: "%02d:%02d", v / 60, v % 60) }

/// Darstellung laufender AlarmKit-Timer und schlummernder Wecker.
struct AlarmLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<TageshainAlarmMetadata>.self) { context in
            HStack(spacing: 14) {
                Image(systemName: context.attributes.metadata?.symbol ?? "timer").font(.title2).foregroundStyle(context.attributes.tintColor)
                VStack(alignment: .leading) { Text(verbatim: context.attributes.metadata?.name ?? "Timer").font(.headline).lineLimit(1); Countdown(state: context.state).font(.title.weight(.semibold)) }
                Spacer()
                Controls(state: context.state, metadata: context.attributes.metadata)
            }.padding().tint(context.attributes.tintColor)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Label(context.attributes.metadata?.name ?? "Timer", systemImage: context.attributes.metadata?.symbol ?? "timer").lineLimit(1) }
                DynamicIslandExpandedRegion(.trailing) { Countdown(state: context.state).font(.title2.weight(.semibold)) }
                DynamicIslandExpandedRegion(.bottom) { Controls(state: context.state, metadata: context.attributes.metadata) }
            } compactLeading: { Image(systemName: context.attributes.metadata?.symbol ?? "timer") } compactTrailing: { Countdown(state: context.state).frame(maxWidth: 54) } minimal: { Image(systemName: context.attributes.metadata?.symbol ?? "timer") }
                .keylineTint(context.attributes.tintColor)
        }
    }

    private struct Countdown: View {
        let state: AlarmPresentationState
        var body: some View {
            Group {
                switch state.mode {
                case .countdown(let c): Text(timerInterval: min(Date.now, c.fireDate)...c.fireDate, countsDown: true)
                case .paused(let p): Text(verbatim: clock(p.totalCountdownDuration - p.previouslyElapsedDuration))
                default: Text(verbatim: "00:00")
                }
            }.monospacedDigit().multilineTextAlignment(.trailing)
        }
    }

    private struct Controls: View {
        let state: AlarmPresentationState
        let metadata: TageshainAlarmMetadata?
        var body: some View {
            if let metadata, metadata.purpose == .timer {
                HStack {
                    if case .paused = state.mode { button("resume", "Fortsetzen", "play.fill", metadata) } else { button("pause", "Pause", "pause.fill", metadata) }
                    button("stop", "Beenden", "xmark", metadata)
                }
            }
        }
        private func button(_ action: String, _ title: String, _ symbol: String, _ m: TageshainAlarmMetadata) -> some View {
            Button(intent: TimerControlIntent(sourceID: m.sourceID, action: action)) { Image(systemName: symbol) }.buttonBorderShape(.circle).accessibilityLabel(title)
        }
    }
}

struct SessionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivityAttributes.self) { context in
            let s = context.state
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(context.attributes.title, systemImage: s.symbol).font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Remaining(end: s.totalEnd, paused: s.isPaused ? s.totalRemaining : nil).font(.subheadline)
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: stage(context)).font(.headline).lineLimit(1)
                    Spacer()
                    if !context.isStale { Remaining(end: s.stageEnd, paused: s.isPaused ? s.stageRemaining : nil).font(.title2.weight(.semibold)) }
                }
                Bar(state: s)
                if context.attributes.purpose != .block { Buttons(id: context.attributes.sourceID, isPaused: s.isPaused, isRoutine: context.attributes.purpose == .routine) }
            }.padding().tint(Color(hex: s.colorHex))
        } dynamicIsland: { context in
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: s.symbol).font(.title2).foregroundStyle(Color(hex: s.colorHex)) }
                DynamicIslandExpandedRegion(.center) { Text(verbatim: stage(context)).font(.headline).lineLimit(1) }
                DynamicIslandExpandedRegion(.trailing) { Remaining(end: s.totalEnd, paused: s.isPaused ? s.totalRemaining : nil) }
                DynamicIslandExpandedRegion(.bottom) { VStack { Bar(state: s); if context.attributes.purpose != .block { Buttons(id: context.attributes.sourceID, isPaused: s.isPaused, isRoutine: context.attributes.purpose == .routine) } } }
            } compactLeading: { Image(systemName: s.symbol).foregroundStyle(Color(hex: s.colorHex)) } compactTrailing: { Remaining(end: s.totalEnd, paused: s.isPaused ? s.totalRemaining : nil).frame(maxWidth: 54) } minimal: { Image(systemName: s.symbol) }
        }
    }

    /// Ab dem Ende des Abschnitts (`isStale`) wird der mitgelieferte nächste Abschnitt gezeigt.
    private func stage(_ c: ActivityViewContext<SessionActivityAttributes>) -> String {
        guard c.isStale else { return c.state.stage }
        return c.state.nextStage.map { "Jetzt: \($0)" } ?? "Zeit abgelaufen"
    }

    private struct Remaining: View {
        let end: Date
        let paused: TimeInterval?
        var body: some View { Group { if let paused { Text(verbatim: clock(paused)) } else { Text(timerInterval: min(Date.now, end)...end, countsDown: true) } }.monospacedDigit().multilineTextAlignment(.trailing) }
    }

    private struct Bar: View {
        let state: SessionActivityAttributes.ContentState
        var body: some View {
            if state.isPaused { ProgressView(value: 0.5).hidden().overlay { Label("Pausiert", systemImage: "pause.fill").font(.caption) } } else {
                ProgressView(timerInterval: min(state.totalStart, state.totalEnd)...state.totalEnd, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
            }
        }
    }

    private struct Buttons: View {
        let id: String, isPaused: Bool, isRoutine: Bool
        var body: some View {
            HStack {
                Button(intent: SessionControlIntent(sourceID: id, action: "toggle")) { Label(isPaused ? "Weiter" : "Pause", systemImage: isPaused ? "play.fill" : "pause.fill") }
                Button(intent: SessionControlIntent(sourceID: id, action: "next")) { Label(isRoutine ? "Erledigt" : "Nächster", systemImage: isRoutine ? "checkmark" : "forward.fill") }
            }.font(.subheadline)
        }
    }
}
