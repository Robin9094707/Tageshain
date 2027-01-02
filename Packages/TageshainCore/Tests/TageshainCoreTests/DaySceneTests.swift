import Foundation
import Testing
@testable import TageshainCore

@Suite struct DaySceneTests {
    @Test func coversTheWholeDay() {
        for phase in DayPhase.allCases { #expect(DayPhase(hour: phase.sampleHour) == phase) }
        #expect(DayPhase(hour: 0) == .night && DayPhase(hour: 4.4) == .night && DayPhase(hour: 4.5) == .blueHour)
        #expect(DayPhase(hour: 24) == .night && DayPhase(hour: -1) == .night && DayPhase(hour: 31) == .sunrise)
    }

    @Test func offersManyDistinctScenes() {
        #expect(DayScene.all.count == 24 && Set(DayScene.all).count == 24)
        #expect(Set(DayScene.all.map(\.motif)) == Set(SceneMotif.allCases))
    }

    @Test func changesWithTimeAndDay() {
        let day = Day(2027, 1, 4)
        #expect(DayScene(day: day, minute: 420).phase == .sunrise)
        #expect(DayScene(day: day, minute: 420) == DayScene(day: day, minute: 429))
        #expect(Set([420, 430, 440].map { DayScene(day: day, minute: $0).motif }).count == 3)
        // Wer jeden Tag zur selben Minute öffnet, sieht trotzdem Abwechslung.
        #expect(Set((0..<3).map { DayScene(day: day.adding($0), minute: 420).motif }).count == 3)
    }

    @Test func followsTheSeasons() {
        #expect(Season(month: 1) == .winter && Season(month: 4) == .spring && Season(month: 7) == .summer && Season(month: 10) == .autumn && Season(month: 12) == .winter)
    }
}
