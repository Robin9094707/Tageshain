import Foundation

public enum FederalState: String, Codable, CaseIterable, Identifiable, Sendable {
    case bw, by, be, bb, hb, hh, he, mv, ni, nw, rp, sl, sn, st, sh, th
    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .bw: "Baden-Württemberg"
        case .by: "Bayern"
        case .be: "Berlin"
        case .bb: "Brandenburg"
        case .hb: "Bremen"
        case .hh: "Hamburg"
        case .he: "Hessen"
        case .mv: "Mecklenburg-Vorpommern"
        case .ni: "Niedersachsen"
        case .nw: "Nordrhein-Westfalen"
        case .rp: "Rheinland-Pfalz"
        case .sl: "Saarland"
        case .sn: "Sachsen"
        case .st: "Sachsen-Anhalt"
        case .sh: "Schleswig-Holstein"
        case .th: "Thüringen"
        }
    }
}

public enum HolidayKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case neujahr, heiligeDreiKoenige, frauentag, karfreitag, ostersonntag, ostermontag, tagDerArbeit
    case tagDerBefreiung, himmelfahrt, pfingstsonntag, pfingstmontag, fronleichnam, volksaufstand
    case friedensfest, mariaeHimmelfahrt, weltkindertag, deutscheEinheit, reformationstag
    case allerheiligen, bussUndBettag, ersterWeihnachtstag, zweiterWeihnachtstag
    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .neujahr: "Neujahr"
        case .heiligeDreiKoenige: "Heilige Drei Könige"
        case .frauentag: "Internationaler Frauentag"
        case .karfreitag: "Karfreitag"
        case .ostersonntag: "Ostersonntag"
        case .ostermontag: "Ostermontag"
        case .tagDerArbeit: "Tag der Arbeit"
        case .tagDerBefreiung: "Tag der Befreiung"
        case .himmelfahrt: "Christi Himmelfahrt"
        case .pfingstsonntag: "Pfingstsonntag"
        case .pfingstmontag: "Pfingstmontag"
        case .fronleichnam: "Fronleichnam"
        case .volksaufstand: "75. Jahrestag des Volksaufstands"
        case .friedensfest: "Augsburger Friedensfest"
        case .mariaeHimmelfahrt: "Mariä Himmelfahrt"
        case .weltkindertag: "Weltkindertag"
        case .deutscheEinheit: "Tag der Deutschen Einheit"
        case .reformationstag: "Reformationstag"
        case .allerheiligen: "Allerheiligen"
        case .bussUndBettag: "Buß- und Bettag"
        case .ersterWeihnachtstag: "1. Weihnachtstag"
        case .zweiterWeihnachtstag: "2. Weihnachtstag"
        }
    }
}

public struct Holiday: Hashable, Identifiable, Sendable {
    public let kind: HolidayKind
    public let day: Day
    public var id: String { "\(kind.rawValue)-\(day)" }
    public var name: String { kind.name }
}

/// Feiertage, die nur in einzelnen Gemeinden gelten. Der Benutzer entscheidet selbst.
public struct RegionalHolidayOptions: Codable, Hashable, Sendable {
    /// Bayern: Gemeinden mit überwiegend katholischer Bevölkerung.
    public var mariaeHimmelfahrtBayern = false
    /// Einzelne Gemeinden in Sachsen und Thüringen.
    public var fronleichnamRegional = false
    /// Nur Stadtgebiet Augsburg.
    public var friedensfestAugsburg = false
    public init() {}
}

/// Lokale Feiertagsberechnung nach den Feiertagsgesetzen der Länder.
/// Die Regeln und ihre zeitliche Gültigkeit sind in ARCHITECTURE.md dokumentiert.
public enum HolidayCalculator {
    /// Gregorianische Osterformel (Meeus/Jones/Butcher).
    public static func easterSunday(_ year: Int) -> Day {
        let a = year % 19, b = year / 100, c = year % 100
        let d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4, k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let n = h + l - 7 * m + 114
        return Day(year, n / 31, n % 31 + 1)
    }

    /// Mittwoch vor dem 23. November.
    public static func repentanceDay(_ year: Int) -> Day {
        var day = Day(year, 11, 22)
        while day.weekday != 3 { day = day.adding(-1) }
        return day
    }

    public static func holidays(year: Int, state: FederalState,
                                regional: RegionalHolidayOptions = .init()) -> [Holiday] {
        let easter = easterSunday(year)
        var result: [Holiday] = []
        func add(_ kind: HolidayKind, _ day: Day, if condition: Bool = true) {
            if condition { result.append(Holiday(kind: kind, day: day)) }
        }
        func isIn(_ states: FederalState...) -> Bool { states.contains(state) }

        add(.neujahr, Day(year, 1, 1))
        add(.heiligeDreiKoenige, Day(year, 1, 6), if: isIn(.bw, .by, .st))
        add(.frauentag, Day(year, 3, 8), if: (state == .be && year >= 2019) || (state == .mv && year >= 2023))
        add(.karfreitag, easter.adding(-2))
        add(.ostersonntag, easter, if: state == .bb)
        add(.ostermontag, easter.adding(1))
        add(.tagDerArbeit, Day(year, 5, 1))
        add(.tagDerBefreiung, Day(year, 5, 8), if: state == .be && (year == 2020 || year == 2025))
        add(.himmelfahrt, easter.adding(39))
        add(.pfingstsonntag, easter.adding(49), if: state == .bb)
        add(.pfingstmontag, easter.adding(50))
        add(.fronleichnam, easter.adding(60), if: isIn(.bw, .by, .he, .nw, .rp, .sl)
            || (regional.fronleichnamRegional && isIn(.sn, .th)))
        add(.volksaufstand, Day(year, 6, 17), if: state == .be && year == 2028)
        add(.friedensfest, Day(year, 8, 8), if: state == .by && regional.friedensfestAugsburg)
        add(.mariaeHimmelfahrt, Day(year, 8, 15), if: state == .sl || (state == .by && regional.mariaeHimmelfahrtBayern))
        add(.weltkindertag, Day(year, 9, 20), if: state == .th && year >= 2019)
        add(.deutscheEinheit, Day(year, 10, 3), if: year >= 1990)
        add(.reformationstag, Day(year, 10, 31), if: isIn(.bb, .mv, .sn, .st, .th)
            || (isIn(.hb, .hh, .ni, .sh) && year >= 2018) || year == 2017)
        add(.allerheiligen, Day(year, 11, 1), if: isIn(.bw, .by, .nw, .rp, .sl))
        add(.bussUndBettag, repentanceDay(year), if: state == .sn)
        add(.ersterWeihnachtstag, Day(year, 12, 25))
        add(.zweiterWeihnachtstag, Day(year, 12, 26))
        return result.sorted { $0.day < $1.day }
    }
}

/// Kleiner Zwischenspeicher, da die Planung dieselben Jahre sehr oft abfragt.
final class HolidayCache: @unchecked Sendable {
    struct Key: Hashable { let year: Int; let state: FederalState; let regional: RegionalHolidayOptions }
    static let shared = HolidayCache()
    private let lock = NSLock()
    private var storage: [Key: [Day: Holiday]] = [:]

    func holiday(on day: Day, state: FederalState, regional: RegionalHolidayOptions) -> Holiday? {
        let key = Key(year: day.year, state: state, regional: regional)
        lock.lock()
        defer { lock.unlock() }
        if let known = storage[key] { return known[day] }
        let list = HolidayCalculator.holidays(year: day.year, state: state, regional: regional)
        // Fallen zwei Feiertage zusammen (z. B. 1. Mai und Himmelfahrt 2008), genügt einer.
        let map = Dictionary(list.map { ($0.day, $0) }, uniquingKeysWith: { first, _ in first })
        if storage.count > 200 { storage.removeAll() }
        storage[key] = map
        return map[day]
    }
}
