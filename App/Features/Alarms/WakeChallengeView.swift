import SwiftUI
import TageshainCore

struct WakeChallengeView: View {
    let alarmID: UUID
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        let alarm = model.alarms.first { $0.id == alarmID }
        NavigationStack {
            VStack(spacing: 24) {
                Text(verbatim: "Guten Morgen").font(.largeTitle.bold())
                Text(verbatim: alarm?.name ?? "Wecker").foregroundStyle(.secondary)
                Spacer(minLength: 0)
                switch alarm?.wakeTask.kind ?? .none {
                case .math, .mathSeries: MathTask(difficulty: level(alarm), count: alarm?.wakeTask.kind == .math ? 1 : WakeChallenge.mathCount(level(alarm)), onDone: done)
                case .typeText: TextTask(difficulty: level(alarm), onDone: done)
                case .numberOrder: NumberTask(count: WakeChallenge.sequenceLength(level(alarm)) + 2, onDone: done)
                case .memory: PatternTask(length: WakeChallenge.sequenceLength(level(alarm)), usesSymbols: true, onDone: done)
                case .colorPattern: PatternTask(length: WakeChallenge.sequenceLength(level(alarm)), usesSymbols: false, onDone: done)
                case .none: Button("Ich bin wach", action: done).buttonStyle(.glassProminent).controlSize(.extraLarge)
                }
                Spacer(minLength: 0)
                Button("Ohne Aufgabe beenden", action: done).buttonStyle(.glass)
                Text("Beendet auch alle Folgealarme von heute.").font(.footnote).foregroundStyle(.secondary)
            }
            .padding().frame(maxWidth: .infinity, maxHeight: .infinity).themedBackground()
        }
        .interactiveDismissDisabled()
    }

    private func level(_ a: AlarmDefinition?) -> WakeTask.Difficulty { a?.wakeTask.difficulty ?? .easy }

    private func done() {
        Haptics.play(.success)
        model.confirmAwake(alarmID)
        model.router.wakeAlarmID = nil
    }
}

private struct MathTask: View {
    let difficulty: WakeTask.Difficulty
    let count: Int
    let onDone: () -> Void
    @State private var problem = WakeChallenge.MathProblem(text: "", answer: 0)
    @State private var solved = 0
    @State private var input = ""
    @State private var isWrong = false
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 18) {
            if count > 1 { Text(verbatim: "\(solved + 1) von \(count)").font(.subheadline).foregroundStyle(.secondary) }
            Text(verbatim: problem.text).font(.system(size: 44, weight: .bold, design: .rounded)).minimumScaleFactor(0.5)
            TextField("Ergebnis", text: $input).keyboardType(.numberPad).multilineTextAlignment(.center).font(.title).textFieldStyle(.roundedBorder).frame(maxWidth: 200).focused($isFocused)
            if isWrong { Text("Noch nicht ganz. Versuch es noch einmal.").font(.footnote).foregroundStyle(.secondary) }
            Button("Prüfen", action: check).buttonStyle(.glassProminent).disabled(input.isEmpty)
        }.onAppear { next(); isFocused = true }
    }

    private func next() {
        var g = SystemRandomNumberGenerator()
        problem = WakeChallenge.math(difficulty, using: &g)
        input = ""
    }

    private func check() {
        guard Int(input.trimmingCharacters(in: .whitespaces)) == problem.answer else { isWrong = true; input = ""; Haptics.play(.warning); return }
        isWrong = false
        solved += 1
        if solved >= count { onDone() } else { next() }
    }
}

private struct TextTask: View {
    let difficulty: WakeTask.Difficulty
    let onDone: () -> Void
    @State private var phrase = ""
    @State private var input = ""

    var body: some View {
        VStack(spacing: 18) {
            Text("Tippe diesen Satz ab").foregroundStyle(.secondary)
            Text(verbatim: phrase).font(.title2.weight(.semibold)).multilineTextAlignment(.center)
            TextField("Satz", text: $input, axis: .vertical).textFieldStyle(.roundedBorder).autocorrectionDisabled()
            Button("Prüfen") { if WakeChallenge.matches(input, phrase) { onDone() } else { Haptics.play(.warning) } }.buttonStyle(.glassProminent).disabled(input.isEmpty)
        }.onAppear {
            var g = SystemRandomNumberGenerator()
            phrase = WakeChallenge.phrase(difficulty, using: &g)
        }
    }
}

private struct NumberTask: View {
    let count: Int
    let onDone: () -> Void
    @State private var numbers: [Int] = []
    @State private var next = 1

    var body: some View {
        VStack(spacing: 18) {
            Text(verbatim: "Tippe die Zahlen von 1 bis \(count) der Reihe nach an").multilineTextAlignment(.center).foregroundStyle(.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) {
                ForEach(numbers, id: \.self) { n in
                    Button { tap(n) } label: { Text(verbatim: "\(n)").font(.title.bold()).frame(maxWidth: .infinity, minHeight: 60) }.buttonStyle(.glass).disabled(n < next)
                }
            }
        }.onAppear { numbers = Array(1...count).shuffled() }
    }

    private func tap(_ n: Int) {
        guard n == next else { next = 1; Haptics.play(.warning); return }
        Haptics.play(.selection)
        next += 1
        if next > count { onDone() }
    }
}

/// Reihenfolge ansehen und nachtippen. Farben tragen zusätzlich Symbole für Farbfehlsichtige.
private struct PatternTask: View {
    let length: Int
    let usesSymbols: Bool
    let onDone: () -> Void
    @State private var pattern: [Int] = []
    @State private var position = 0
    @State private var highlighted: Int?
    @State private var isShowing = true
    private let colors: [Color] = [.green, .orange, .blue, .pink]
    private let symbols = ["leaf.fill", "sun.max.fill", "drop.fill", "heart.fill"]
    private let names = ["Grün, Blatt", "Orange, Sonne", "Blau, Tropfen", "Rosa, Herz"]

    var body: some View {
        VStack(spacing: 18) {
            Text(isShowing ? "Merke dir die Reihenfolge" : "Tippe sie jetzt nach").foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(0..<4, id: \.self) { i in
                    Button { tap(i) } label: {
                        Image(systemName: symbols[i]).font(.largeTitle).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 90)
                            .background((usesSymbols ? Color.accentColor : colors[i]).opacity(highlighted == i ? 1 : 0.45), in: .rect(cornerRadius: 20))
                    }.buttonStyle(.plain).disabled(isShowing).accessibilityLabel(names[i])
                }
            }
            Button("Noch einmal zeigen") { Task { await show() } }.buttonStyle(.glass).disabled(isShowing)
        }.task {
            pattern = (0..<length).map { _ in Int.random(in: 0..<4) }
            await show()
        }
    }

    private func show() async {
        isShowing = true
        position = 0
        try? await Task.sleep(for: .milliseconds(600))
        for i in pattern {
            highlighted = i
            AccessibilityNotification.Announcement(names[i]).post()
            try? await Task.sleep(for: .milliseconds(650))
            highlighted = nil
            try? await Task.sleep(for: .milliseconds(200))
        }
        isShowing = false
    }

    private func tap(_ i: Int) {
        guard i == pattern[position] else { Haptics.play(.warning); Task { await show() }; return }
        Haptics.play(.selection)
        position += 1
        if position == pattern.count { onDone() }
    }
}
