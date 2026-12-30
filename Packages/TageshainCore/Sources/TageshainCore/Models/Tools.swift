import Foundation

/// Rechnet die Schwerkraft des Geräts in Winkel um. Achsen wie bei iOS: x nach rechts, y nach oben, z aus dem Bildschirm heraus.
public struct LevelAngles: Hashable, Sendable {
    public enum Mode: String, Codable, CaseIterable, Sendable {
        /// Gerät liegt auf einer Fläche.
        case flat
        /// Gerät steht mit einer Kante auf.
        case edge
        public var title: String { self == .flat ? "Fläche" : "Kante" }
    }

    public var mode: Mode
    /// Neigung nach rechts (Fläche) oder Abweichung von der Waagerechten bzw. Senkrechten (Kante), in Grad.
    public var x: Double
    /// Neigung nach oben, nur bei der Fläche.
    public var y: Double

    public init(mode: Mode, x: Double, y: Double = 0) {
        self.mode = mode
        self.x = x
        self.y = y
    }

    /// `previous` verhindert, dass die Anzeige am Übergang hin und her springt.
    public init(gravityX gx: Double, y gy: Double, z gz: Double, previous: Mode? = nil) {
        let isFlat = abs(gz) > (previous == .flat ? 0.68 : previous == .edge ? 0.82 : 0.75)
        if isFlat {
            self.init(mode: .flat, x: Self.degrees(atan2(gx, abs(gz))), y: Self.degrees(atan2(gy, abs(gz))))
        } else {
            let turn = Self.degrees(atan2(gx, -gy))
            self.init(mode: .edge, x: turn - (turn / 90).rounded() * 90)
        }
    }

    private static func degrees(_ radians: Double) -> Double { radians * 180 / .pi }

    /// Größte Neigung in Grad, immer positiv.
    public var total: Double {
        guard mode == .flat else { return abs(x) }
        let a = tan(x * .pi / 180), b = tan(y * .pi / 180)
        return Self.degrees(atan((a * a + b * b).squareRoot()))
    }
    public func relative(to zero: LevelAngles?) -> LevelAngles {
        guard let zero, zero.mode == mode else { return self }
        return LevelAngles(mode: mode, x: x - zero.x, y: y - zero.y)
    }
    public var isLevel: Bool { total < 0.3 }

    /// Gefälle in Prozent; das Zehnfache ist der Höhenunterschied in Millimetern je Meter.
    public static func percent(_ degrees: Double) -> Double { tan(abs(degrees) * .pi / 180) * 100 }
}

/// Gesicherte Messung der Wasserwaage.
public struct LevelReading: Record {
    public static let kind = RecordKind.levelReading
    public var id = UUID()
    public var title = ""
    public var note = ""
    public var mode: LevelAngles.Mode = .flat
    public var x = 0.0
    public var y = 0.0
    /// Gemessen gegenüber einem selbst gesetzten Nullpunkt.
    public var isRelative = false
    public var measuredAt = Date(timeIntervalSince1970: 0)
    /// Frei eingetragen oder der Name eines gespeicherten Ortes, zum Beispiel „Wohnzimmer“.
    public var place = ""
    public var latitude: Double?
    public var longitude: Double?
    public init() {}
    public init(_ angles: LevelAngles, isRelative: Bool = false, at date: Date) {
        mode = angles.mode
        x = angles.x
        y = angles.y
        self.isRelative = isRelative
        measuredAt = date
    }

    public var angles: LevelAngles { LevelAngles(mode: mode, x: x, y: y) }
}

extension Place {
    /// Gespeicherter Ort, in dessen Umkreis die Koordinate liegt.
    public static func nearest(latitude: Double, longitude: Double, in places: [Place]) -> Place? {
        places.filter(\.isValid).map { ($0, $0.distance(latitude: latitude, longitude: longitude)) }.filter { $0.1 <= max($0.0.radius, 100) }.min { $0.1 < $1.1 }?.0
    }

    /// Meter, für kurze Strecken genau genug.
    public func distance(latitude lat: Double, longitude lon: Double) -> Double {
        let r = Double.pi / 180
        let x = (lon - longitude) * r * cos((lat + latitude) / 2 * r), y = (lat - latitude) * r
        return (x * x + y * y).squareRoot() * 6_371_000
    }
}

/// Einfacher Zähler, auf Wunsch jeden Tag wieder bei null.
public struct TallyCounter: Record {
    public static let kind = RecordKind.counter
    public var id = UUID()
    public var title = ""
    public var symbol = "number"
    public var colorHex = "#2F8F9D"
    public var count = 0
    public var resetsDaily = false
    /// Tag der letzten Änderung.
    public var day: Day?
    public var goal: Int?
    public var createdAt = Date(timeIntervalSince1970: 0)
    public init() {}

    public func value(on today: Day) -> Int { resetsDaily && day != today ? 0 : count }

    public mutating func add(_ step: Int, on today: Day) {
        count = min(max(0, value(on: today) + step), 999_999)
        day = today
    }
}

/// Kleine Rechnungen des Werkzeugkastens. Beträge in Cent, damit nichts verloren geht.
public enum EverydayMath {
    /// Teilt gerecht auf; übrige Cent verteilen sich auf die ersten Personen.
    public static func split(cents: Int, tipPercent: Int, people: Int) -> (total: Int, shares: [Int]) {
        let people = max(1, people), cents = max(0, cents)
        let total = cents + Int((Double(cents) * Double(max(0, tipPercent)) / 100).rounded())
        return (total, (0..<people).map { total / people + ($0 < total % people ? 1 : 0) })
    }

    public static func discount(cents: Int, percent: Double) -> (price: Int, saved: Int) {
        let saved = Int((Double(max(0, cents)) * min(max(percent, 0), 100) / 100).rounded())
        return (max(0, cents) - saved, saved)
    }

    public enum Comparison: Hashable, Sendable { case first(percent: Int), second(percent: Int), same }
    /// Vergleicht den Grundpreis zweier Packungen mit derselben Einheit; der Prozentwert ist die Ersparnis.
    public static func compare(_ a: (cents: Int, amount: Double), _ b: (cents: Int, amount: Double)) -> Comparison? {
        guard a.cents > 0, b.cents > 0, a.amount > 0, b.amount > 0 else { return nil }
        let first = Double(a.cents) / a.amount, second = Double(b.cents) / b.amount
        if abs(first - second) < max(first, second) * 0.0005 { return .same }
        let percent = max(1, Int(((1 - min(first, second) / max(first, second)) * 100).rounded()))
        return first < second ? .first(percent: percent) : .second(percent: percent)
    }
}
