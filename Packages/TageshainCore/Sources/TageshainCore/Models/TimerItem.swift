import Foundation

public struct TimerItem: Record {
    public static let kind = RecordKind.timer
    public enum Phase: String, Codable, Sendable { case idle, running, paused, finished }

    public var id = UUID()
    public var name = "Timer"
    public var symbol = "timer"
    public var colorHex = "#3E7D5A"
    public var duration: TimeInterval = 600
    public var phase: Phase = .idle
    /// Absoluter Endzeitpunkt – dadurch übersteht ein Timer jeden Neustart.
    public var endDate: Date?
    public var remainingWhenPaused: TimeInterval = 0
    public var repeats = false
    public var isTemplate = false
    /// Zugehöriger AlarmKit-Alarm.
    public var systemAlarmID: UUID?
    public var finishedAt: Date?

    public init() {}
    public init(name: String, duration: TimeInterval, symbol: String = "timer", colorHex: String = "#3E7D5A", isTemplate: Bool = false) {
        self.name = name
        self.duration = duration
        self.symbol = symbol
        self.colorHex = colorHex
        self.isTemplate = isTemplate
    }

    public func remaining(now: Date) -> TimeInterval {
        switch phase {
        case .idle: return duration
        case .paused: return remainingWhenPaused
        case .finished: return 0
        case .running: return max(0, endDate?.timeIntervalSince(now) ?? 0)
        }
    }

    public mutating func start(now: Date) {
        phase = .running
        endDate = now.addingTimeInterval(duration)
        finishedAt = nil
    }

    public mutating func pause(now: Date) {
        guard phase == .running else { return }
        remainingWhenPaused = remaining(now: now)
        phase = .paused
        endDate = nil
    }

    public mutating func resume(now: Date) {
        guard phase == .paused else { return }
        endDate = now.addingTimeInterval(remainingWhenPaused)
        phase = .running
    }

    public mutating func add(_ seconds: TimeInterval, now: Date) {
        switch phase {
        case .running: endDate = max(now, endDate ?? now).addingTimeInterval(seconds)
        case .paused: remainingWhenPaused = max(0, remainingWhenPaused + seconds)
        case .idle: duration = max(1, duration + seconds)
        case .finished:
            phase = .running
            finishedAt = nil
            endDate = now.addingTimeInterval(seconds)
        }
    }

    public mutating func reset() {
        phase = .idle
        endDate = nil
        remainingWhenPaused = 0
        finishedAt = nil
    }

    /// Gleicht den Zustand nach App-Neustart ab. Gibt `true` zurück, wenn der Timer abgelaufen ist.
    @discardableResult
    public mutating func settle(now: Date) -> Bool {
        guard phase == .running, let end = endDate, end <= now else { return false }
        phase = .finished
        finishedAt = end
        endDate = nil
        return true
    }

    public static let presets: [TimerItem] = [
        .init(name: "Kochen", duration: 600, symbol: "frying.pan.fill", colorHex: "#C07A2C"),
        .init(name: "Pause", duration: 900, symbol: "cup.and.saucer.fill", colorHex: "#8A6A4F"),
        .init(name: "Konzentration", duration: 1500, symbol: "brain.head.profile", colorHex: "#3B6FB5"),
        .init(name: "Lernen", duration: 2700, symbol: "book.fill", colorHex: "#5B5FA8"),
        .init(name: "Haushalt", duration: 1200, symbol: "house.fill", colorHex: "#C4506A"),
        .init(name: "Sport", duration: 1800, symbol: "figure.run", colorHex: "#3E7D5A"),
        .init(name: "Therapie", duration: 3000, symbol: "person.2.fill", colorHex: "#7A5BB0")
    ]
}

/// Stoppuhr auf Basis absoluter Zeitpunkte.
public struct Stopwatch: Codable, Hashable, Sendable {
    public var startedAt: Date?
    public var accumulated: TimeInterval = 0
    /// Gesamtzeit am Ende jeder Runde.
    public var laps: [TimeInterval] = []
    public init() {}

    public var isRunning: Bool { startedAt != nil }
    public func elapsed(now: Date) -> TimeInterval { accumulated + (startedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0) }
    public mutating func start(now: Date) { if startedAt == nil { startedAt = now } }
    public mutating func stop(now: Date) {
        accumulated = elapsed(now: now)
        startedAt = nil
    }
    public mutating func lap(now: Date) { laps.append(elapsed(now: now)) }
    public mutating func reset() { self = Stopwatch() }
    public var lapDurations: [TimeInterval] { zip(laps, [0] + laps).map { $0 - $1 } }
}
