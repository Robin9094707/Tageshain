#if DEBUG
import Foundation
import TageshainCore
import UIKit

/// Synthetische Daten ausschließlich für UI-Tests und Screenshots; nicht Teil des Release-Builds.
@MainActor
enum DemoData {
    static func fill(_ model: AppModel) {
        let today = model.today
        model.updateSettings {
            $0.hasOnboarded = true
            $0.therapyEnabled = true
            $0.therapyIntroSeen = true
            $0.dashboard = ProcessInfo.processInfo.arguments.contains("-store") ? AppSettings.standardDashboard : DashboardCard.allCases
            $0.simpleMode = ProcessInfo.processInfo.arguments.contains("-simple")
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
        var concert = Countdown()
        concert.title = "Konzert mit Freunden"
        concert.day = today.adding(24)
        concert.symbol = "music.note"
        concert.colorHex = "#7A5BB0"
        var birthday = Countdown()
        birthday.title = "Geburtstag"
        birthday.day = Day(2000, 3, 14)
        birthday.symbol = "birthday.cake.fill"
        birthday.repeatsYearly = true
        // Künstlich erzeugtes Bild, kein echtes Foto.
        var photo = StoredPhoto()
        photo.jpeg = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 900), format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).jpegData(withCompressionQuality: 0.8) { context in
            let colors = [UIColor(red: 0.16, green: 0.12, blue: 0.36, alpha: 1), UIColor(red: 0.85, green: 0.35, blue: 0.5, alpha: 1), UIColor(red: 0.99, green: 0.75, blue: 0.45, alpha: 1)].map(\.cgColor)
            if let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: nil) { context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 200, y: 900), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }
            for i in 0..<60 {
                UIColor.white.withAlphaComponent(0.08 + Double(i % 5) * 0.05).setFill()
                let r = Double(12 + i * 7 % 46)
                context.cgContext.fillEllipse(in: CGRect(x: Double(i * 173 % 900), y: Double(i * 97 % 700), width: r, height: r))
            }
        }
        model.save(photo)
        var home = Place()
        home.name = "Zuhause"
        home.symbol = "house.fill"
        home.latitude = 52.5
        home.longitude = 13.4
        model.save(home)
        concert.photoID = photo.id
        concert.startDay = today.adding(-20)
        concert.time = TimeOfDay(20)
        var shower = Commitment()
        shower.title = "Duschen"
        shower.symbol = "shower.fill"
        shower.colorHex = "#2F8F9D"
        shower.startDay = today.adding(-20)
        shower.time = TimeOfDay(19, 30)
        shower.confirmation = .hold
        for offset in [-9, -7, -6, -4, -3, -1] { shower.answer(on: today.adding(offset), isDone: offset != -4, now: .now) }
        var walk = Commitment()
        walk.title = "Spazieren gehen"
        walk.symbol = "figure.walk"
        walk.colorHex = "#3E7D5A"
        walk.startDay = today.adding(-20)
        walk.time = TimeOfDay(17)
        walk.confirmation = .tap
        model.save([shower, walk])
        var design = WidgetDesign.templates[5]
        design.id = UUID()
        design.photoID = photo.id
        design.content = .countdown
        design.name = "Konzertabend"
        model.save(design)
        model.save([concert, birthday])
        var dentist = Departure()
        dentist.title = "Zahnarzt"
        let arrival = Date.now.addingTimeInterval(70 * 60)
        dentist.day = Day(arrival)
        dentist.arrival = TimeOfDay(arrival)
        dentist.steps = Array(Departure.suggestions[0...1]) + [Departure.suggestions[3]]
        model.save(dentist)
        var linen = LastTime.suggestions[0], hair = LastTime.suggestions[3]
        for offset in [-44, -30, -15] { linen.mark(today.adding(offset)) }
        for offset in [-120, -75, -31] { hair.mark(today.adding(offset)) }
        model.save([linen, hair])
        var book = StoredThing(title: "Bohrmaschine", place: "Keller", symbol: "wrench.and.screwdriver.fill")
        book.lentTo = "Kim"
        book.lentDay = today.adding(-9)
        model.save([StoredThing(title: "Reisepass", place: "Schreibtisch, oberste Schublade", symbol: "book.closed.fill"), book])
        var shelf = LevelReading(LevelAngles(mode: .edge, x: 0.4), at: today.adding(-2).date(at: TimeOfDay(16, 20)))
        shelf.title = "Regal"
        shelf.place = "Wohnzimmer"
        model.save(shelf)
        var water = TallyCounter()
        water.title = "Gläser Wasser"
        water.symbol = "drop.fill"
        water.resetsDaily = true
        water.goal = 8
        water.add(3, on: today)
        model.save(water)
        // Erledigtes aus dieser und der letzten Woche für den Hain.
        let finished = ["Altglas wegbringen", "Paket abholen", "Rechnung bezahlen", "Fenster putzen", "Blumen umtopfen", "Bücher zurückgeben", "Batterien kaufen", "Termin vereinbaren", "Keller aufräumen"]
        model.save(zip([0, 0, 1, 1, 1, 3, 3, 4, 6], finished).map { offset, title in
            var r = Reminder(title: title)
            r.isCompleted = true
            r.completedAt = today.adding(-offset - 1).date(at: TimeOfDay(12))
            r.completedDays = [today.adding(-offset - 1)]
            return r
        })
        var s = TherapySession()
        s.day = today.adding(1)
        s.segments = TherapyLayout.examples[0].segments
        model.save(s)
        if ProcessInfo.processInfo.arguments.contains("-notify") {
            // Echte Mitteilung in der nächsten Minute, um das Antippen zu prüfen.
            let soon = Date.now.addingTimeInterval(75)
            var r = Reminder(title: "Fenster schließen", dueDay: Day(soon), dueTime: TimeOfDay(soon))
            r.details = "Es soll heute noch regnen."
            model.save(r)
            Task { await model.notifications.requestAuthorization(); await model.syncNow() }
        }
    }
}
#endif
