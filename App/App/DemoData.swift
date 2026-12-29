#if DEBUG
import Foundation
import TageshainCore

/// Synthetische Daten ausschließlich für UI-Tests und Screenshots; nicht Teil des Release-Builds.
@MainActor
enum DemoData {
    static func fill(_ model: AppModel) {
        let today = model.today
        model.updateSettings {
            $0.hasOnboarded = true
            $0.therapyEnabled = true
            $0.therapyIntroSeen = true
            $0.dashboard = DashboardCard.allCases
        }
        var paper = Reminder(title: "Unterlagen abgeben", dueDay: today, dueTime: TimeOfDay(23, 30))
        paper.priority = .high
        paper.categoryID = ItemCategory.defaults[1].id
        var plants = Reminder(title: "Pflanzen gießen", dueDay: today, recurrence: RecurrenceRule(.weekly))
        plants.symbol = "leaf.fill"
        model.save([paper, plants, Reminder(title: "Fahrrad reparieren")])
        model.save([PlannerEvent(title: "Frühstück", day: today, start: TimeOfDay(7), duration: 30, style: .pause),
                    PlannerEvent(title: "Arbeit", day: today, start: TimeOfDay(8), duration: 420, style: .block),
                    PlannerEvent(title: "Einkaufen", day: today, start: TimeOfDay(16), duration: 45),
                    PlannerEvent(title: "Sport", day: today, start: TimeOfDay(18), duration: 60)])
        var work = AlarmDefinition(name: "Arbeit", time: TimeOfDay(6), schedule: .workweek)
        work.skipsHolidays = true
        work.pausesOnVacation = true
        model.save([work, AlarmDefinition(name: "Wochenende", time: TimeOfDay(9), schedule: .weekend)])
        var list = ShoppingList(name: "Wocheneinkauf")
        list.items = ShoppingParser.parse("Milch, Brot, 2 Äpfel und 6 Eier")
        list.items[0].isDone = true
        model.save(list)
        var routine = Routine.suggestions[0]
        routine.startDay = today
        model.save(routine)
        model.save(Vacation(title: "Bergurlaub", start: today.adding(12), end: today.adding(19)))
        var s = TherapySession()
        s.day = today.adding(1)
        s.segments = TherapyLayout.examples[0].segments
        model.save(s)
    }
}
#endif
