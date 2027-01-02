import Foundation

/// Abschnitt des Tages mit eigener Stimmung für Begrüßung und Kopfbereich.
public enum DayPhase: String, CaseIterable, Sendable, Identifiable {
    case blueHour, sunrise, morning, noon, afternoon, sunset, evening, night
    public var id: String { rawValue }

    public init(hour: Double) {
        var h = hour.truncatingRemainder(dividingBy: 24)
        if h < 0 { h += 24 }
        switch h {
        case 4.5..<6: self = .blueHour
        case 6..<8.5: self = .sunrise
        case 8.5..<11: self = .morning
        case 11..<14: self = .noon
        case 14..<16.5: self = .afternoon
        case 16.5..<19: self = .sunset
        case 19..<21.5: self = .evening
        default: self = .night
        }
    }

    public var title: String {
        switch self {
        case .blueHour: "Blaue Stunde"
        case .sunrise: "Sonnenaufgang"
        case .morning: "Vormittag"
        case .noon: "Mittag"
        case .afternoon: "Nachmittag"
        case .sunset: "Sonnenuntergang"
        case .evening: "Abend"
        case .night: "Nacht"
        }
    }

    /// Typische Uhrzeit für Vorschauen.
    public var sampleHour: Double {
        switch self {
        case .blueHour: 5.3
        case .sunrise: 7
        case .morning: 9.75
        case .noon: 12.5
        case .afternoon: 15.25
        case .sunset: 18
        case .evening: 20.75
        case .night: 23.5
        }
    }

    public var motifs: [SceneMotif] {
        switch self {
        case .blueHour: [.mist, .birds, .fireflies]
        case .sunrise: [.birds, .mist, .balloons]
        case .morning: [.butterflies, .seeds, .seasonal]
        case .noon: [.sunbeams, .kites, .butterflies]
        case .afternoon: [.balloons, .paperPlane, .seasonal]
        case .sunset: [.birds, .lanterns, .seasonal]
        case .evening: [.fireflies, .lanterns, .constellation]
        case .night: [.shootingStars, .aurora, .constellation]
        }
    }
}

/// Was sich in einer Szene bewegt.
public enum SceneMotif: String, CaseIterable, Sendable {
    case mist, birds, fireflies, balloons, butterflies, seeds, seasonal, sunbeams, kites, paperPlane, lanterns, shootingStars, aurora, constellation

    public var title: String {
        switch self {
        case .mist: "Morgennebel"
        case .birds: "Vogelzug"
        case .fireflies: "Glühwürmchen"
        case .balloons: "Heißluftballons"
        case .butterflies: "Schmetterlinge"
        case .seeds: "Pusteblumen"
        case .seasonal: "Jahreszeit"
        case .sunbeams: "Sonnenstrahlen"
        case .kites: "Drachen"
        case .paperPlane: "Papierflieger"
        case .lanterns: "Himmelslaternen"
        case .shootingStars: "Sternschnuppen"
        case .aurora: "Polarlicht"
        case .constellation: "Sternbild"
        }
    }
}

public enum Season: Sendable {
    case spring, summer, autumn, winter
    public init(month: Int) {
        switch month {
        case 3...5: self = .spring
        case 6...8: self = .summer
        case 9...11: self = .autumn
        default: self = .winter
        }
    }
}

/// Eine Szene: Tageszeit und Motiv.
public struct DayScene: Hashable, Sendable, Identifiable {
    public let phase: DayPhase
    public let motif: SceneMotif
    public var id: String { "\(phase.rawValue)-\(motif.rawValue)" }

    public init(phase: DayPhase, motif: SceneMotif) {
        self.phase = phase
        self.motif = motif
    }

    /// Alle zehn Minuten ein anderes Motiv, an jedem Tag um eins versetzt. So braucht es keinen gespeicherten Zähler.
    public init(day: Day, minute: Int, hour: Double? = nil) {
        phase = DayPhase(hour: hour ?? Double(minute) / 60)
        motif = phase.motifs[(day.number + minute / 10) % phase.motifs.count]
    }

    public static let all: [DayScene] = DayPhase.allCases.flatMap { phase in phase.motifs.map { DayScene(phase: phase, motif: $0) } }
}
