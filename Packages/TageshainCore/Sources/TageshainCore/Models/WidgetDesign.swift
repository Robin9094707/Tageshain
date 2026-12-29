import Foundation

/// Eigenes Bild, bereits verkleinert und ohne Aufnahmedaten. Liegt in der Datenbank und damit auch in jeder Sicherung.
public struct StoredPhoto: Record {
    public static let kind = RecordKind.photo
    public var id = UUID()
    public var jpeg = Data()
    public init() {}
}

/// Ein selbst gestaltetes Widget.
public struct WidgetDesign: Record {
    public static let kind = RecordKind.widgetDesign

    public enum Content: String, Codable, CaseIterable, Sendable {
        case countdown, date, nextEvent, tasks, commitments, alarm, grove, text, photo
        public var title: String {
            switch self {
            case .countdown: "Countdown"
            case .date: "Datum"
            case .nextEvent: "Nächster Termin"
            case .tasks: "Aufgaben"
            case .commitments: "Dranbleiben"
            case .alarm: "Nächster Wecker"
            case .grove: "Mein Hain"
            case .text: "Eigener Text"
            case .photo: "Nur Bild"
            }
        }
        public var symbol: String {
            switch self {
            case .countdown: "gift.fill"
            case .date: "calendar"
            case .nextEvent: "calendar.badge.clock"
            case .tasks: "checklist"
            case .commitments: "checkmark.seal.fill"
            case .alarm: "alarm.fill"
            case .grove: "tree.fill"
            case .text: "quote.opening"
            case .photo: "photo.fill"
            }
        }
    }
    public enum Background: String, Codable, CaseIterable, Sendable {
        case gradient, photo, landscape, plain
        public var title: String {
            switch self {
            case .gradient: "Verlauf"
            case .photo: "Eigenes Bild"
            case .landscape: "Landschaft"
            case .plain: "Schlicht"
            }
        }
    }
    public enum Lettering: String, Codable, CaseIterable, Sendable {
        case rounded, standard, serif, mono
        public var title: String {
            switch self {
            case .rounded: "Rund"
            case .standard: "Klar"
            case .serif: "Klassisch"
            case .mono: "Technisch"
            }
        }
    }
    public enum Position: String, Codable, CaseIterable, Sendable {
        case top, center, bottom
        public var title: String {
            switch self {
            case .top: "Oben"
            case .center: "Mitte"
            case .bottom: "Unten"
            }
        }
    }

    public var id = UUID()
    public var name = "Mein Widget"
    public var content: Content = .date
    public var countdownID: UUID?
    public var text = ""
    public var background: Background = .gradient
    public var colorHex = "#3E7D5A"
    public var secondHex = "#2F8F9D"
    public var photoID: UUID?
    /// Senkrechter Bildausschnitt: 0 = oben, 1 = unten.
    public var photoFocus = 0.5
    /// Waagerechter Ausschnitt und Vergrößerung; `nil` = Mitte und volle Größe. Optional, damit alte Widget-Daten lesbar bleiben.
    public var photoFocusX: Double?
    public var photoZoom: Double?
    /// Abdunklung des Bildes für bessere Lesbarkeit.
    public var dim = 0.35
    public var lettering: Lettering = .rounded
    public var position: Position = .bottom
    public var usesLightText = true
    public var showsSymbol = true
    public init() {}

    public init(name: String, content: Content, background: Background, color: String, second: String, lettering: Lettering = .rounded, position: Position = .bottom, text: String = "") {
        self.name = name
        self.content = content
        self.background = background
        colorHex = color
        secondHex = second
        self.lettering = lettering
        self.position = position
        self.text = text
    }

    /// Ausgangspunkte für eigene Entwürfe.
    public static let templates: [WidgetDesign] = ([
        .init(name: "Tageslandschaft", content: .date, background: .landscape, color: "#3E7D5A", second: "#2F8F9D", position: .top),
        .init(name: "Vorfreude", content: .countdown, background: .gradient, color: "#C4506A", second: "#E8A33D"),
        .init(name: "Abendhimmel", content: .nextEvent, background: .gradient, color: "#3F3D72", second: "#C4506A"),
        .init(name: "Mein Satz", content: .text, background: .gradient, color: "#2F8F9D", second: "#6C63C7", lettering: .serif, position: .center, text: "Schritt für Schritt."),
        .init(name: "Dranbleiben", content: .commitments, background: .gradient, color: "#23483A", second: "#3E7D5A"),
        .init(name: "Lieblingsbild", content: .photo, background: .photo, color: "#5A6B7B", second: "#23483A")
    ] as [WidgetDesign]).enumerated().map { index, design in
        // Feste Kennungen, damit Vorlagen auch direkt in „Widget bearbeiten“ wählbar sind.
        var design = design
        design.id = UUID(uuidString: "7A6E0000-0000-4000-8000-0000000001\(index + 10)")!
        return design
    }
}
