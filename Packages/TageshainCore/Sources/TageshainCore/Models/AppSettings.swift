import Foundation

public enum DashboardCard: String, Codable, CaseIterable, Identifiable, Sendable {
    case progress, quickActions, nextAlarm, nextEvent, reminders, timers, routines, shopping, vacation, therapy, countdown, grove, commitments, departure, evening, lastTime, timeline
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .progress: "Mein Tag"
        case .quickActions: "Schnellaktionen"
        case .nextAlarm: "Nächster Wecker"
        case .nextEvent: "Termine"
        case .reminders: "Offene Aufgaben"
        case .timers: "Aktive Timer"
        case .routines: "Routinen"
        case .shopping: "Einkaufslisten"
        case .vacation: "Urlaub"
        case .therapy: "Nächste Therapie"
        case .countdown: "Vorfreude"
        case .grove: "Mein Hain"
        case .commitments: "Dranbleiben"
        case .departure: "Losgehen"
        case .evening: "Abendblick"
        case .lastTime: "Zuletzt gemacht"
        case .timeline: "Zeitleiste"
        }
    }
    public var symbol: String {
        switch self {
        case .progress: "circle.dotted.circle"
        case .quickActions: "bolt.fill"
        case .nextAlarm: "alarm.fill"
        case .nextEvent: "calendar"
        case .reminders: "checklist"
        case .timers: "timer"
        case .routines: "sparkles"
        case .shopping: "cart.fill"
        case .vacation: "beach.umbrella.fill"
        case .therapy: "person.2.fill"
        case .countdown: "gift.fill"
        case .grove: "tree.fill"
        case .commitments: "checkmark.seal.fill"
        case .departure: "figure.walk"
        case .evening: "moon.haze.fill"
        case .lastTime: "arrow.trianglehead.counterclockwise"
        case .timeline: "calendar.day.timeline.left"
        }
    }
}

public struct AppearanceSettings: Codable, Hashable, Sendable {
    public enum Scheme: String, Codable, CaseIterable, Sendable {
        case system, light, dark, daytime
        public var title: String { ["System", "Hell", "Dunkel", "Nach Uhrzeit"][Self.allCases.firstIndex(of: self)!] }
    }
    public enum Theme: String, Codable, CaseIterable, Sendable {
        case original, morningDew, evening, sunrise, midnight, minimal, custom, daytime
        public var title: String {
            switch self {
            case .original: "Tageshain Original"
            case .morningDew: "Morgentau"
            case .evening: "Abendruhe"
            case .sunrise: "Sonnenaufgang"
            case .midnight: "Mitternacht"
            case .minimal: "Minimalistisch"
            case .custom: "Individuell"
            case .daytime: "Tageszeit"
            }
        }
    }
    public enum HapticStrength: String, Codable, CaseIterable, Sendable {
        case soft, normal, strong
        public var title: String { ["Dezent", "Standard", "Kräftig"][Self.allCases.firstIndex(of: self)!] }
    }
    public enum HapticGroup: String, Codable, CaseIterable, Identifiable, Sendable {
        case tap, slide, success, warning, breathing, launch
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .tap: "Tippen und Schalten"
            case .slide: "Schieben und Blättern"
            case .success: "Hinzufügen und Erledigen"
            case .warning: "Hinweise und Fehler"
            case .breathing: "Atempause"
            case .launch: "Begrüßung beim Start"
            }
        }
    }
    public enum Glass: String, Codable, CaseIterable, Sendable {
        case regular, clear
        public var title: String { self == .regular ? "Regulär" : "Klar" }
    }
    public enum Density: String, Codable, CaseIterable, Sendable {
        case compact, spacious
        public var title: String { self == .compact ? "Kompakt" : "Großzügig" }
    }

    public var scheme: Scheme = .system
    public var theme: Theme = .daytime
    /// Design „Tageszeit“: Stärke der Stimmung und ob die Akzentfarbe mitwandert.
    public var daytimeStrength = 1.0
    public var daytimeAccent = true
    /// Nur für die Darstellung „Nach Uhrzeit“.
    public var darkFrom = TimeOfDay(20)
    public var darkUntil = TimeOfDay(7)
    public var glass: Glass = .regular
    public var density: Density = .spacious
    public var accentHex = "#3E7D5A"
    public var backgroundHex = "#DCE9DF"
    /// Leer = Systemfarbe für Karten.
    public var cardHex = ""
    public var usesGradient = true
    public var haptics = true
    public var hapticStrength: HapticStrength = .normal
    /// Ausgeschaltete Haptik-Gruppen (`HapticGroup.rawValue`).
    public var mutedHaptics: Set<String> = []
    public var animations = true
    /// Kurze Begrüßung, wenn die App neu gestartet wird.
    public var launchAnimation = true
    public init() {}
}

/// Alle Einstellungen als ein Datensatz mit fester ID.
public struct AppSettings: Record {
    public static let kind = RecordKind.settings
    public static let fixedID = UUID(uuidString: "7A6E0000-0000-4000-8000-000000000001")!

    public enum HeaderStyle: String, Codable, CaseIterable, Sendable {
        case landscape, photo, plain, none
        public var title: String { ["Landschaft", "Eigenes Bild", "Schlicht", "Ohne"][Self.allCases.firstIndex(of: self)!] }
    }

    public static let currentDashboard = 5
    /// Die Zeitleiste zeigt Termine, Vorhaben und Routinen bereits; deren Karten bleiben unter „Weitere Karten“ wählbar.
    public static let standardDashboard: [DashboardCard] = [.timeline, .departure, .evening, .reminders, .timers, .nextAlarm, .countdown, .grove, .shopping, .lastTime, .vacation]
    public static let standardCompact: [DashboardCard] = [.nextAlarm, .countdown, .grove, .shopping]
    /// Auslieferungszustand vor der Zeitleiste auf der Startseite.
    static let listDashboard: [DashboardCard] = [.progress, .departure, .evening, .nextEvent, .reminders, .timers, .nextAlarm, .countdown, .commitments, .grove, .shopping, .routines, .lastTime, .vacation]
    /// Auslieferungszustand vor dem zentralen Plus.
    static let previousDashboard: [DashboardCard] = [.progress, .quickActions, .nextEvent, .reminders, .timers, .nextAlarm, .countdown, .commitments, .grove, .shopping, .routines, .vacation]
    /// Auslieferungszustand vor den halben Karten.
    static let formerDashboard: [DashboardCard] = [.progress, .quickActions, .nextAlarm, .nextEvent, .reminders, .timers, .commitments, .countdown, .routines, .grove, .shopping, .vacation]

    /// Bringt neue Standards genau einmal zu bestehenden Einstellungen. Eigene Anordnungen und Designs bleiben unangetastet.
    public mutating func adoptNewStandards(isNew: Bool) {
        if isNew {
            compactCards = Self.standardCompact
        } else {
            if dashboardRevision < 2 {
                let new: [DashboardCard] = dashboardRevision < 1 ? [.countdown, .grove, .commitments] : [.commitments]
                dashboard += new.filter { !dashboard.contains($0) }
            }
            if dashboardRevision < 3, dashboard == Self.formerDashboard {
                dashboard = Self.previousDashboard
                compactCards = Self.standardCompact
            }
            if dashboardRevision < 4 {
                // Das Plus ersetzt die Schnellaktionen. Wer sie selbst angepasst hat, behält sie.
                if quickActions == QuickAction.standard { dashboard.removeAll { $0 == .quickActions } }
                let place = dashboard.first == .progress ? 1 : 0
                dashboard.insert(contentsOf: [.departure, .evening].filter { !dashboard.contains($0) }, at: place)
                if !dashboard.contains(.lastTime) { dashboard.insert(.lastTime, at: dashboard.last == .vacation ? dashboard.count - 1 : dashboard.count) }
            }
            if dashboardRevision < 5 {
                if dashboard.filter({ $0 != .therapy }) == Self.listDashboard {
                    dashboard = Self.standardDashboard + (dashboard.contains(.therapy) ? [.therapy] : [])
                } else {
                    // Eigene Anordnung: Die Zeitleiste kommt nach oben und ersetzt nur die Terminkarte.
                    dashboard.removeAll { $0 == .nextEvent }
                    if !dashboard.contains(.timeline) { dashboard.insert(.timeline, at: 0) }
                }
            }
            if appearanceRevision < 1, appearance.theme == .original { appearance.theme = .daytime }
        }
        dashboardRevision = Self.currentDashboard
        appearanceRevision = 1
    }

    public var id = AppSettings.fixedID
    public var hasOnboarded = false
    /// Einfacher Modus: nur das Wichtigste, größer dargestellt. Alle Daten und Einstellungen bleiben unberührt.
    public var simpleMode = false
    public var nickname = ""
    public var birthday: Day?
    public var startTab = "today"
    public var appearance = AppearanceSettings()
    public var dashboard = AppSettings.standardDashboard
    /// Karten in halber Breite; zwei nebeneinander teilen sich eine Zeile.
    public var compactCards: [DashboardCard] = []
    /// Eigene Farbe je Karte (`DashboardCard.rawValue`).
    public var cardColors: [String: String] = [:]
    public var quickActions = QuickAction.standard
    public var header: HeaderStyle = .landscape
    public var headerPhotoID: UUID?
    public var headerPhotoFocus = 0.5
    public var headerPhotoFocusX: Double?
    public var headerPhotoZoom: Double?
    public var headerShowsNext = true
    /// Einmalige Umstellung auf das Design „Tageszeit“, nur wenn vorher nichts eigenes gewählt war.
    public var appearanceRevision = 0
    /// Stand der Karten, der schon angeboten wurde. Neue Karten erscheinen nach einem Update genau einmal von selbst.
    public var dashboardRevision = 0
    public var work = WorkSettings()

    // Optionale Module
    public var therapyEnabled = false
    public var therapyIntroSeen = false
    public var householdEnabled = true
    public var assistantEnabled = true
    public var moodEnabled = false
    public var easterEggs = true
    public var natureMode = false

    /// Gemeinsame Zeiteinteilung aller Therapietermine; leer = mitgelieferte Einteilung.
    public var therapyPlanSegments: [TherapySegment] = []
    public var therapyPlanMinutes = 60

    // Datenschutz
    public var locksTherapy = false
    public var locksApp = false
    public var hidesInSwitcher = true
    public var discreetTherapy = true
    public var includesInBackup = false
    public var siriEnabled = true
    public var spotlightEnabled = false
    public var widgetsShowTitles = true

    // Verhalten
    public var notificationPreferences: [String: NotificationPreference] = [:]
    public var showsBadge = false
    /// Antippen einer Mitteilung zeigt zuerst eine Vorschau; sonst öffnet sich direkt der Inhalt.
    public var notificationOpensPreview = true
    public var allDayTime = TimeOfDay(9)
    /// Ab dann bietet die Heute-Seite den Abendblick an.
    public var eveningFrom = TimeOfDay(18)
    /// Letzter Tag, an dem der Abendblick abgeschlossen wurde.
    public var eveningDoneDay: Day?
    public var snoozeMinutes = 15
    public var plannerBuffer = 0
    public var reminderSort: ReminderGrouping.Sort = .due
    public var keepsAlarmHistory = false
    public var keepsTimerHistory = false
    public var stopwatch = Stopwatch()

    // Werkzeugkasten
    /// Feinabgleich des Lineals mit einer Karte; 1 = Standardmaß.
    public var rulerScale = 1.0
    /// Zuletzt benutzte Auswahl beim Entscheiden.
    public var decisionOptions: [String] = []

    public init() {}
}
