import ActivityKit
import Foundation
import TageshainCore

/// Live Activities für Therapie, Routinen und Zeitblöcke – ausschließlich lokal aktualisiert.
///
/// Einschränkung: Läuft die App nicht, kann sie den nächsten Abschnitt nicht selbst setzen. Countdown und
/// Fortschritt zeichnet iOS weiter; ab `staleDate` zeigt die Ansicht den mitgelieferten nächsten Abschnitt an.
@MainActor
enum SessionActivityService {
    static var isAvailable: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    static func refresh(_ model: AppModel) async {
        guard !ProcessInfo.processInfo.arguments.contains("-uitest") else { return }
        var wanted: [String: (SessionActivityAttributes, SessionActivityAttributes.ContentState)] = [:]
        let now = Date.now
        if model.settings.therapyEnabled {
            for s in model.sessions {
                guard let run = s.run, !run.isFinished(now: now) else { continue }
                let discreet = model.settings.discreetTherapy
                let p = run.position(now: now)
                let segment = run.segments[p.index]
                let next = p.index + 1 < run.segments.count ? run.segments[p.index + 1].name : nil
                let state = SessionActivityAttributes.ContentState(
                    stage: discreet ? "Abschnitt \(p.index + 1) von \(run.segments.count)" : segment.name,
                    nextStage: next.map { discreet ? "Nächster Abschnitt" : $0 }, symbol: discreet ? "circle.dotted" : segment.symbol, colorHex: segment.colorHex,
                    stageStart: now.addingTimeInterval(-p.segmentElapsed), stageEnd: now.addingTimeInterval(p.segmentRemaining),
                    totalStart: now.addingTimeInterval(-p.totalElapsed), totalEnd: now.addingTimeInterval(p.totalRemaining),
                    isPaused: run.pausedAt != nil, stageRemaining: p.segmentRemaining, totalRemaining: p.totalRemaining)
                wanted[s.id.uuidString] = (.init(purpose: .therapy, sourceID: s.id.uuidString, title: discreet ? "Termin" : s.title), state)
            }
        }
        for r in model.routines {
            guard let run = r.run, let step = r.currentStep else { continue }
            let reference = run.pausedAt ?? now
            let stageEnd = run.stepStartedAt.addingTimeInterval(Double(max(1, step.minutes)) * 60)
            let open = r.steps.filter { !run.doneSteps.contains($0.id) && !run.skippedSteps.contains($0.id) }
            let rest = open.dropFirst().reduce(0) { $0 + $1.minutes }
            let stageRemaining = max(0, stageEnd.timeIntervalSince(reference))
            let state = SessionActivityAttributes.ContentState(
                stage: step.title, nextStage: open.dropFirst().first?.title, symbol: r.symbol, colorHex: r.colorHex,
                stageStart: run.stepStartedAt, stageEnd: max(stageEnd, run.stepStartedAt.addingTimeInterval(1)), totalStart: run.startedAt,
                totalEnd: max(stageEnd, now).addingTimeInterval(Double(rest) * 60), isPaused: run.pausedAt != nil,
                stageRemaining: stageRemaining, totalRemaining: stageRemaining + Double(rest) * 60)
            wanted[r.id.uuidString] = (.init(purpose: .routine, sourceID: r.id.uuidString, title: r.name), state)
        }

        for activity in Activity<SessionActivityAttributes>.activities {
            let id = activity.attributes.sourceID
            if activity.attributes.purpose == .block, activity.content.state.totalEnd > now { continue }
            if let (_, state) = wanted.removeValue(forKey: id) {
                await activity.update(ActivityContent(state: state, staleDate: state.isPaused ? nil : state.stageEnd))
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        guard isAvailable else { return }
        for (attributes, state) in wanted.values {
            _ = try? Activity.request(attributes: attributes, content: ActivityContent(state: state, staleDate: state.isPaused ? nil : state.stageEnd), pushType: nil)
        }
    }

    /// Zeitblock aus der Planung auf dem Sperrbildschirm anzeigen.
    static func showBlock(_ event: PlannerEvent, day: Day, colorHex: String) {
        let start = day.date(at: event.start)
        let end = start.addingTimeInterval(Double(event.durationMinutes) * 60)
        guard isAvailable, end > .now else { return }
        let state = SessionActivityAttributes.ContentState(stage: event.title, nextStage: nil, symbol: event.symbol, colorHex: colorHex,
                                                           stageStart: start, stageEnd: end, totalStart: start, totalEnd: end)
        _ = try? Activity.request(attributes: SessionActivityAttributes(purpose: .block, sourceID: event.id.uuidString, title: event.title),
                                  content: ActivityContent(state: state, staleDate: end), pushType: nil)
    }

    static func endAll() async {
        for activity in Activity<SessionActivityAttributes>.activities { await activity.end(nil, dismissalPolicy: .immediate) }
    }
}
