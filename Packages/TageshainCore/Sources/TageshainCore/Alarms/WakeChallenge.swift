import Foundation

/// Inhalte der Aufwachaufgaben, ohne Oberfläche testbar.
public enum WakeChallenge {
    public struct MathProblem: Hashable, Sendable {
        public let text: String
        public let answer: Int
        public init(text: String, answer: Int) {
            self.text = text
            self.answer = answer
        }
    }

    public static func math<R: RandomNumberGenerator>(_ d: WakeTask.Difficulty, using g: inout R) -> MathProblem {
        switch d {
        case .veryEasy:
            let a = Int.random(in: 1...9, using: &g), b = Int.random(in: 1...9, using: &g)
            return .init(text: "\(a) + \(b)", answer: a + b)
        case .easy:
            let a = Int.random(in: 11...50, using: &g), b = Int.random(in: 2...10, using: &g)
            return .init(text: "\(a) − \(b)", answer: a - b)
        case .medium:
            let a = Int.random(in: 3...9, using: &g), b = Int.random(in: 3...9, using: &g), c = Int.random(in: 1...20, using: &g)
            return .init(text: "\(a) × \(b) + \(c)", answer: a * b + c)
        case .hard:
            let a = Int.random(in: 12...19, using: &g), b = Int.random(in: 4...9, using: &g), c = Int.random(in: 11...47, using: &g) // höchstens 12 × 4 − 47: Die Zahlentastatur hat kein Minus
            return .init(text: "\(a) × \(b) − \(c)", answer: a * b - c)
        }
    }

    public static func mathCount(_ d: WakeTask.Difficulty) -> Int { [2, 3, 3, 4][d.rawValue] }
    public static func sequenceLength(_ d: WakeTask.Difficulty) -> Int { [3, 4, 5, 7][d.rawValue] }

    public static let phrases = [
        ["Guten Morgen", "Ich bin wach"],
        ["Der Tag kann beginnen", "Heute wird ein guter Tag"],
        ["Ich stehe jetzt auf und öffne das Fenster", "Frische Luft bringt mich in Schwung"],
        ["Im Hain erwacht langsam der Morgen, und ich bin dabei", "Schritt für Schritt finde ich heute meinen eigenen Rhythmus"]
    ]

    public static func phrase<R: RandomNumberGenerator>(_ d: WakeTask.Difficulty, using g: inout R) -> String {
        phrases[d.rawValue].randomElement(using: &g) ?? "Guten Morgen"
    }

    /// Großschreibung, Satzzeichen und doppelte Leerzeichen zählen nicht.
    public static func matches(_ input: String, _ phrase: String) -> Bool {
        func normalize(_ s: String) -> [String] {
            s.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        }
        return normalize(input) == normalize(phrase)
    }
}
