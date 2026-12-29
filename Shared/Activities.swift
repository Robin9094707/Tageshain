import ActivityKit
import AlarmKit
import Foundation

struct TageshainAlarmMetadata: AlarmMetadata {
    enum Purpose: String, Codable, Hashable, Sendable { case alarm, timer, therapy }
    var purpose: Purpose
    var name: String
    var symbol: String
    /// ID des Weckers bzw. Timers in Tageshain.
    var sourceID: String
}

/// Live Activity für laufende Therapie, Routinen und Zeitblöcke.
struct SessionActivityAttributes: ActivityAttributes {
    enum Purpose: String, Codable, Hashable, Sendable { case therapy, routine, block }

    struct ContentState: Codable, Hashable {
        var stage: String
        var nextStage: String?
        var symbol: String
        var colorHex: String
        var stageStart: Date
        var stageEnd: Date
        var totalStart: Date
        var totalEnd: Date
        var isPaused = false
        var stageRemaining: TimeInterval = 0
        var totalRemaining: TimeInterval = 0
    }

    var purpose: Purpose
    var sourceID: String
    var title: String
}
