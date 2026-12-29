import SwiftUI
import TageshainCore

extension AppModel {
    func grove(containing day: Day) -> GroveWeek { GroveWeek(containing: day, reminders: reminders, logs: routineLogs, commitments: commitments) }
}

struct GroveCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let week = model.grove(containing: model.today)
        Button { model.router.sheet = .grove } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    CardHeader(title: "Mein Hain", symbol: "tree.fill")
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
                GroveScene(week: week, today: model.today).frame(height: 116)
                Text(verbatim: GroveText.summary(week)).font(.subheadline).foregroundStyle(.secondary)
            }.card()
        }.buttonStyle(.plain).accessibilityElement(children: .combine)
    }
}

enum GroveText {
    static func summary(_ week: GroveWeek) -> String {
        switch week.total {
        case 0: "Hier wächst für jeden Tag ein Baum, sobald du etwas erledigst."
        case 1: "Diese Woche: 1 Sache erledigt"
        default: "Diese Woche: \(week.total) Dinge erledigt"
        }
    }
}

/// Sieben Plätze von Montag bis Sonntag. Je mehr erledigt ist, desto größer der Baum.
struct GroveScene: View {
    let week: GroveWeek
    let today: Day
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let counts = week.counts
        VStack(spacing: 6) {
            GroveCanvas(counts: counts, accent: theme.accent)
            .background(LinearGradient(colors: scheme == .dark ? [theme.accent.opacity(0.10), theme.accent.opacity(0.22)] : [Color(hex: "#D3EAF3"), Color(hex: "#F1F6EA")], startPoint: .top, endPoint: .bottom))
            .clipShape(.rect(cornerRadius: 18, style: .continuous))
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    let isToday = week.start.adding(i) == today
                    Text(verbatim: GermanText.shortWeekday(i + 1)).font(.caption2.weight(isToday ? .bold : .regular)).foregroundStyle(isToday ? theme.accent : .secondary).frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(counts.enumerated().map { "\(GermanText.weekday($0.offset + 1)): \($0.element)" }.joined(separator: ", "))
    }
}

/// Wochenrückblick zum Blättern.
struct GroveView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var offset = 0

    var body: some View {
        let week = model.grove(containing: model.today.adding(offset * 7))
        NavigationStack {
            ScrollView {
                VStack(spacing: theme.spacing) {
                    HStack {
                        Button("Vorherige Woche", systemImage: "chevron.left") { offset -= 1 }
                        Spacer()
                        VStack(spacing: 2) {
                            Text(verbatim: offset == 0 ? "Diese Woche" : offset == -1 ? "Letzte Woche" : "Woche \(week.start.isoWeek)").font(.headline)
                            Text(verbatim: "\(GermanText.dayMonth(week.start)) bis \(GermanText.dayMonth(week.start.adding(6)))").font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Nächste Woche", systemImage: "chevron.right") { offset += 1 }.disabled(offset == 0)
                    }.labelStyle(.iconOnly).buttonStyle(.glass)
                    GroveScene(week: week, today: model.today).frame(height: 170).card()
                    HStack(spacing: theme.spacing) {
                        number(week.tasks.reduce(0, +), "Aufgaben", "checklist")
                        number(week.routines.reduce(0, +), "Routinen", "sparkles")
                    }
                    if !model.commitments.isEmpty { number(week.commitments.reduce(0, +), "Dranbleiben", "checkmark.seal.fill") }
                    if let best = bestDay(week) { Label(best, systemImage: "sun.max.fill").font(.subheadline).card() }
                    Text("Ein Platz ohne Baum ist völlig in Ordnung. Auch Ruhe gehört zum Wachsen.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.top, 4)
                }.padding().animation(theme.animation, value: offset)
            }
            .themedBackground().navigationTitle("Mein Hain").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { dismiss() } } }
        }
    }

    private func bestDay(_ week: GroveWeek) -> String? {
        guard let most = week.counts.max(), most > 1, let i = week.counts.firstIndex(of: most) else { return nil }
        return "Am \(GermanText.weekday(i + 1)) ist am meisten gewachsen."
    }

    private func number(_ value: Int, _ title: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            CardHeader(title: title, symbol: symbol)
            Text(verbatim: "\(value)").font(.system(.largeTitle, design: .rounded, weight: .bold)).contentTransition(.numericText())
        }.card().accessibilityElement(children: .combine)
    }
}
