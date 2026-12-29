import Foundation

public enum ShoppingCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case produce, drinks, bakery, chilled, frozen, household, drugstore, other
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .produce: "Obst und Gemüse"
        case .drinks: "Getränke"
        case .bakery: "Brot und Backwaren"
        case .chilled: "Kühlprodukte"
        case .frozen: "Tiefkühlprodukte"
        case .household: "Haushalt"
        case .drugstore: "Drogerie"
        case .other: "Sonstiges"
        }
    }
    public var symbol: String {
        switch self {
        case .produce: "carrot.fill"
        case .drinks: "waterbottle.fill"
        case .bakery: "birthday.cake.fill"
        case .chilled: "refrigerator.fill"
        case .frozen: "snowflake"
        case .household: "house.fill"
        case .drugstore: "cross.case.fill"
        case .other: "basket.fill"
        }
    }
}

public struct ShoppingItem: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var name = ""
    public var quantity = 1.0
    public var unit = ""
    public var category: ShoppingCategory = .other
    public var notes = ""
    /// Preis je Position in Cent; Ganzzahlen vermeiden Rundungsfehler.
    public var estimatedCents: Int?
    public var actualCents: Int?
    public var isDone = false

    public init(name: String = "", quantity: Double = 1, unit: String = "", category: ShoppingCategory = .other) {
        self.name = name
        self.quantity = quantity
        self.unit = unit
        self.category = category
    }

    public var quantityText: String {
        if quantity == 1 && unit.isEmpty { return "" }
        let number = quantity == quantity.rounded() ? String(Int(quantity)) : String(quantity).replacingOccurrences(of: ".", with: ",")
        return unit.isEmpty ? "\(number) ×" : "\(number) \(unit)"
    }
}

public struct ShoppingList: Record {
    public static let kind = RecordKind.shoppingList
    public var id = UUID()
    public var name = "Einkauf"
    public var symbol = "cart.fill"
    public var colorHex = "#3E7D5A"
    public var items: [ShoppingItem] = []
    public var isArchived = false
    public var createdAt = Date(timeIntervalSince1970: 0)
    public init() {}
    public init(name: String) { self.name = name }

    public var openItems: [ShoppingItem] { items.filter { !$0.isDone } }
    public var progress: Double { items.isEmpty ? 0 : Double(items.count - openItems.count) / Double(items.count) }
    public var estimatedTotal: Int { items.reduce(0) { $0 + ($1.estimatedCents ?? 0) } }
    /// Tatsächlicher Preis, sonst Schätzung – nur für abgehakte Artikel.
    public var spentTotal: Int { items.filter(\.isDone).reduce(0) { $0 + ($1.actualCents ?? $1.estimatedCents ?? 0) } }

    public var exportText: String {
        ([name] + items.map { "\($0.isDone ? "[x]" : "[ ]") " + [$0.quantityText, $0.name].filter { !$0.isEmpty }.joined(separator: " ") })
            .joined(separator: "\n")
    }

    public var exportCSV: String {
        func field(_ s: String) -> String {
            // Führende Formelzeichen entschärfen, damit Tabellenprogramme nichts ausführen.
            let safe = s.first.map { "=+-@".contains($0) } == true ? "'" + s : s
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        func price(_ c: Int?) -> String { c.map { String(format: "%d,%02d", $0 / 100, $0 % 100) } ?? "" }
        let rows = items.map { i in
            [i.name, String(i.quantity).replacingOccurrences(of: ".", with: ","), i.unit, i.category.title, i.notes,
             price(i.estimatedCents), price(i.actualCents), i.isDone ? "ja" : "nein"].map(field).joined(separator: ";")
        }
        return (["Artikel;Menge;Einheit;Kategorie;Notiz;Geschätzt;Bezahlt;Erledigt"] + rows).joined(separator: "\r\n")
    }
}

/// Zerlegt Eingaben wie „Milch, Brot, 2 Äpfel und 6 Eier“ lokal in Artikel.
public enum ShoppingParser {
    static let units = ["kg", "g", "l", "ml", "liter", "gramm", "kilo", "packung", "packungen", "pck", "flasche", "flaschen",
                        "dose", "dosen", "glas", "gläser", "bund", "beutel", "stück", "kiste", "kisten", "becher", "tüte", "tüten", "rolle", "rollen"]
    static let numberWords: [String: Double] = ["ein": 1, "eine": 1, "einen": 1, "zwei": 2, "drei": 3, "vier": 4, "fünf": 5, "sechs": 6,
                                                "sieben": 7, "acht": 8, "neun": 9, "zehn": 10, "zwölf": 12]
    static let keywords: [(ShoppingCategory, [String])] = [
        (.frozen, ["tiefkühl", "pizza", "eiscreme", "speiseeis", "pommes", "tk-"]),
        (.household, ["müllbeutel", "küchenrolle", "spülmittel", "waschmittel", "alufolie", "batterie", "schwamm", "glühbirne", "reiniger"]),
        (.drugstore, ["shampoo", "zahnpasta", "zahnbürste", "seife", "duschgel", "deo", "toilettenpapier", "taschentücher", "pflaster", "creme"]),
        (.drinks, ["wasser", "saft", "cola", "bier", "wein", "limo", "sprudel", "kaffee", "tee"]),
        (.bakery, ["brot", "brötchen", "toast", "baguette", "croissant", "kuchen", "brezel"]),
        (.chilled, ["milch", "käse", "joghurt", "jogurt", "butter", "sahne", "quark", "wurst", "schinken", "eier", "fleisch", "hähnchen", "lachs", "frischkäse"]),
        (.produce, ["apfel", "äpfel", "banane", "birne", "tomate", "gurke", "salat", "kartoffel", "zwiebel", "möhre", "karotte", "paprika",
                    "zitrone", "orange", "beere", "traube", "brokkoli", "knoblauch", "zucchini", "pilz", "avocado", "spinat"])
    ]

    public static func category(for name: String) -> ShoppingCategory {
        let n = name.lowercased()
        let tokens = n.split { !$0.isLetter && $0 != "-" }
        for (category, words) in keywords {
            // Kurze Wörter wie „tee“ zählen nur am Wortende (Kräutertee ja, Steak nein).
            if words.contains(where: { word in word.count <= 3 ? tokens.contains { $0.hasSuffix(word) } : n.contains(word) }) {
                return category
            }
        }
        return .other
    }

    public static func parse(_ text: String) -> [ShoppingItem] {
        // Dezimalkommas („1,5 kg“) schützen, bevor an Kommas getrennt wird.
        let protected = text.replacingOccurrences(of: "([0-9]),([0-9])", with: "$1.$2", options: .regularExpression)
        let normalized = protected.replacingOccurrences(of: "\\s+(und|sowie)\\s+", with: ",", options: [.regularExpression, .caseInsensitive])
        return normalized.split { ",;\n•".contains($0) }.compactMap { part in item(String(part)) }
    }

    static func item(_ raw: String) -> ShoppingItem? {
        var words = raw.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return nil }
        if words[0] == "-" || words[0] == "*" { words.removeFirst() }
        var quantity = 1.0
        var unit = ""
        if words.count > 1, let first = words.first {
            let token = first.lowercased()
            if let n = number(token) ?? numberWords[token] {
                quantity = n
                words.removeFirst()
            } else if let r = token.range(of: "^[0-9]+(\\.[0-9]+)?", options: .regularExpression), let n = Double(token[r]),
                      units.contains(String(token[r.upperBound...])) {
                quantity = n
                unit = String(token[r.upperBound...])
                words.removeFirst()
            }
            if unit.isEmpty, words.count > 1, units.contains(words[0].lowercased().trimmingCharacters(in: .punctuationCharacters)) {
                unit = words.removeFirst()
            }
        }
        let name = words.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        guard !name.isEmpty else { return nil }
        return ShoppingItem(name: name.prefix(1).uppercased() + name.dropFirst(), quantity: quantity, unit: unit, category: category(for: name))
    }

    private static func number(_ token: String) -> Double? {
        let t = token.hasSuffix("x") ? String(token.dropLast()) : token
        guard let v = Double(t), v > 0, v < 100_000 else { return nil }
        return v
    }
}
