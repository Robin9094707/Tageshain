import Foundation

/// Farbstimmung über 24 Stunden. Zwischen den festen Zeiten wird stufenlos gemischt; jede Stunde hat eine helle und eine dunkle Fassung.
public enum DaytimePalette {
    public struct Colors: Hashable, Sendable {
        public var accent: String
        public var light: [String]
        public var dark: [String]
    }

    static let night = Colors(accent: "#5A69B8", light: ["#DADFF3", "#F0EFF9"], dark: ["#0D1532", "#070A17"])
    static let dawn = Colors(accent: "#B45F28", light: ["#FFE3CC", "#FFF6E4"], dark: ["#2C1A13", "#140D0A"])
    static let day = Colors(accent: "#3E7D5A", light: ["#D9ECEF", "#F4F3E6"], dark: ["#10211F", "#0B120F"])
    static let dusk = Colors(accent: "#8C4F86", light: ["#F6DEE3", "#FCEFE2"], dark: ["#27152C", "#130B17"])
    private static let stops: [(hour: Double, colors: Colors)] = [(0, night), (5, night), (6.5, dawn), (8.5, dawn), (10.5, day), (16.5, day), (18.5, dusk), (20, dusk), (22, night), (24, night)]

    /// `strength` 0 bis 1: Wie weit die Stimmung vom Tag abweicht. `movesAccent` lässt auch die Akzentfarbe mitwandern.
    public static func colors(hour: Double, strength: Double = 1, movesAccent: Bool = true) -> Colors {
        var h = hour.truncatingRemainder(dividingBy: 24)
        if h < 0 { h += 24 }
        let i = max(stops.firstIndex { $0.hour >= h } ?? 1, 1)
        let a = stops[i - 1], b = stops[i], t = (h - a.hour) / (b.hour - a.hour)
        let s = min(max(strength, 0), 1)
        func blend(_ x: String, _ y: String, _ base: String) -> String { mix(base, mix(x, y, t), s) }
        return Colors(accent: movesAccent ? blend(a.colors.accent, b.colors.accent, day.accent) : day.accent,
                      light: (0..<2).map { blend(a.colors.light[$0], b.colors.light[$0], day.light[$0]) },
                      dark: (0..<2).map { blend(a.colors.dark[$0], b.colors.dark[$0], day.dark[$0]) })
    }

    static func channels(_ hex: String) -> [Double] {
        let v = Int(hex.drop { $0 == "#" }, radix: 16) ?? 0
        return [Double(v >> 16 & 255), Double(v >> 8 & 255), Double(v & 255)]
    }

    static func mix(_ a: String, _ b: String, _ t: Double) -> String {
        let digits = zip(channels(a), channels(b)).map { x, y -> String in
            let s = String(Int((x + (y - x) * t).rounded()), radix: 16, uppercase: true)
            return s.count == 1 ? "0" + s : s
        }
        return "#" + digits.joined()
    }

    /// Dunkle Darstellung zwischen zwei Uhrzeiten, auch über Mitternacht.
    public static func isDark(at time: TimeOfDay, from start: TimeOfDay, until end: TimeOfDay) -> Bool {
        start <= end ? time >= start && time < end : time >= start || time < end
    }
}
