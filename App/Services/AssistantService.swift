import Foundation
import FoundationModels
import Observation
import TageshainCore

/// Hain-Assistent. Reihenfolge: feste Regeln (jedes Gerät) → optional das lokale Apple-Modell.
/// Es gibt keinen Netzwerkzugriff und keinen Rückgriff auf Cloud-Modelle.
@MainActor
@Observable
final class AssistantService {
    struct Message: Identifiable, Equatable {
        enum Role { case user, assistant }
        let id = UUID()
        let role: Role
        var text: String
        var action: AssistantAction?
        var isDone = false
    }

    enum ModelState: Equatable {
        case available, unsupportedDevice, disabled, notReady, unsupportedLanguage
        var text: String {
            switch self {
            case .available: "Apple Intelligence ist auf diesem Gerät bereit. Alles wird lokal verarbeitet."
            case .unsupportedDevice: "Dieses Gerät unterstützt Apple Intelligence nicht. Einfache Sätze versteht der Assistent trotzdem."
            case .disabled: "Apple Intelligence ist in den iOS-Einstellungen ausgeschaltet. Einfache Sätze funktionieren trotzdem."
            case .notReady: "Das lokale Sprachmodell wird noch vorbereitet. Einfache Sätze funktionieren schon jetzt."
            case .unsupportedLanguage: "Das lokale Sprachmodell unterstützt deine Sprache derzeit nicht. Einfache Sätze funktionieren trotzdem."
            }
        }
    }

    private(set) var messages: [Message] = []
    private(set) var isThinking = false

    static var modelState: ModelState {
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available: return model.supportsLocale(Locale(identifier: "de_DE")) ? .available : .unsupportedLanguage
        case .unavailable(.deviceNotEligible): return .unsupportedDevice
        case .unavailable(.appleIntelligenceNotEnabled): return .disabled
        case .unavailable(.modelNotReady): return .notReady
        case .unavailable: return .notReady
        }
    }

    func send(_ text: String, model: AppModel) async {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty, !isThinking else { return }
        messages.append(Message(role: .user, text: input))
        switch GermanCommandParser.parse(input, now: .now) {
        case .action(let action): propose(action)
        case .query(let query): reply(Self.answer(query, model: model))
        case .unknown:
            guard Self.modelState == .available else {
                reply("Das habe ich nicht verstanden. Versuche zum Beispiel: „Erinnere mich morgen um 18 Uhr an die Wäsche“ oder „Was steht heute an?“")
                return
            }
            isThinking = true
            defer { isThinking = false }
            await askModel(input, model: model)
        }
    }

    private func reply(_ text: String) { messages.append(Message(role: .assistant, text: text)) }
    private func propose(_ action: AssistantAction) {
        messages.append(Message(role: .assistant, text: "Soll ich das für dich anlegen?", action: action))
    }

    // MARK: Lokales Modell

    @Generable
    struct Suggestion {
        @Guide(description: "Art der gewünschten Aktion", .anyOf(["erinnerung", "timer", "einkauf", "routine", "antwort"]))
        var art: String
        @Guide(description: "Kurzer Titel der Erinnerung, des Timers oder der Routine, sonst leer")
        var titel: String
        @Guide(description: "Datum JJJJ-MM-TT, falls genannt, sonst leer")
        var datum: String
        @Guide(description: "Uhrzeit HH:MM, falls genannt, sonst leer")
        var uhrzeit: String
        @Guide(description: "Dauer in Minuten bei Timern, sonst 0")
        var minuten: Int
        @Guide(description: "Artikel bei Einkauf oder Schritte bei Routinen, sonst leer")
        var eintraege: [String]
        @Guide(description: "Freundliche kurze deutsche Antwort, die nur die angegebenen Daten verwendet")
        var antwort: String
    }

    private func askModel(_ input: String, model: AppModel) async {
        let instructions = """
        Du bist der Hain-Assistent in einem deutschen Alltagsplaner. Antworte kurz, ruhig und auf Deutsch. \
        Verwende ausschließlich die gelieferten Daten und erfinde keine Termine. Gib keine medizinischen Ratschläge. \
        Heute ist \(GermanText.long(model.today)) (\(model.today)).
        """
        let session = LanguageModelSession(instructions: instructions)
        do {
            // Therapie- und Stimmungsdaten werden bewusst nicht übergeben.
            let prompt = "Daten:\n\(Self.answer(.today, model: model))\n\nAnfrage: \(input)"
            let result = try await session.respond(to: prompt, generating: Suggestion.self).content
            if let action = Self.action(from: result, today: model.today) { propose(action) } else {
                reply(result.antwort.isEmpty ? "Dazu habe ich gerade keine Idee." : result.antwort)
            }
        } catch {
            reply("Das lokale Modell konnte die Anfrage nicht beantworten. Bitte formuliere sie etwas anders.")
        }
    }

    /// Prüft Modellausgaben streng; ungültige Werte werden verworfen statt geraten.
    static func action(from s: Suggestion, today: Day) -> AssistantAction? {
        let title = s.titel.trimmingCharacters(in: .whitespaces)
        switch s.art {
        case "erinnerung":
            guard !title.isEmpty else { return nil }
            let day = Day(s.datum).flatMap { $0 >= today ? $0 : nil }
            let parts = s.uhrzeit.split(separator: ":").compactMap { Int($0) }
            let time = parts.count == 2 && (0..<24).contains(parts[0]) && (0..<60).contains(parts[1]) ? TimeOfDay(parts[0], parts[1]) : nil
            return .createReminder(title: title, day: day ?? (time == nil ? nil : today), time: time)
        case "timer":
            return (1...1439).contains(s.minuten) ? .startTimer(name: title.isEmpty ? "Timer" : title, minutes: s.minuten) : nil
        case "einkauf":
            let items = s.eintraege.flatMap(ShoppingParser.parse)
            return items.isEmpty ? nil : .addShopping(items)
        case "routine":
            guard !s.eintraege.isEmpty else { return nil }
            var r = Routine()
            r.name = title.isEmpty ? "Neue Routine" : title
            r.startDay = today
            r.steps = s.eintraege.prefix(12).map { RoutineStep(title: $0) }
            return .createRoutine(r)
        default: return nil
        }
    }

    // MARK: Bestätigte Ausführung

    func confirm(_ id: UUID, model: AppModel) {
        guard let i = messages.firstIndex(where: { $0.id == id }), let action = messages[i].action, !messages[i].isDone else { return }
        messages[i].isDone = true
        messages[i].text = Self.execute(action, model: model)
    }

    func dismiss(_ id: UUID) {
        guard let i = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[i].isDone = true
        messages[i].text = "In Ordnung, ich habe nichts geändert."
    }

    static func execute(_ action: AssistantAction, model: AppModel) -> String {
        switch action {
        case .createReminder(let title, let day, let time):
            var r = Reminder(title: title, dueDay: day, dueTime: time)
            r.createdAt = .now
            r.updatedAt = .now
            model.save(r)
            if day != nil { Task { await model.notifications.requestAuthorization(); await model.syncNow() } }
            return "Erinnerung erstellt."
        case .createAlarm(let alarm):
            model.save(alarm)
            Task { await model.alarmService.requestAuthorization(); await model.syncNow() }
            return "Wecker gestellt."
        case .startTimer(let name, let minutes):
            model.startTimer(TimerItem(name: name, duration: Double(minutes) * 60))
            return "Timer gestartet."
        case .addShopping(let items):
            model.addShopping(items)
            return "Auf der Einkaufsliste."
        case .createRoutine(let routine):
            model.save(routine)
            return "Routine erstellt. Du kannst sie jederzeit anpassen."
        case .planTherapy(let count):
            guard model.settings.therapyEnabled, let next = model.nextTherapy() else { return "Es ist kein Therapietermin geplant." }
            var s = next.session
            if !s.segments.isEmpty, !model.followsTherapyPlan(s) { return "Diese Stunde hat bereits Abschnitte. Ich ändere sie nicht – öffne die Therapieplanung, um sie anzupassen." }
            s.segments = TherapyLayout.distributed((0..<count).map {
                TherapySegment(name: "Abschnitt \($0 + 1)", minutes: 1, colorHex: TherapyLayout.palette[$0 % TherapyLayout.palette.count])
            }, duration: s.durationMinutes, evenly: true)
            model.save(s)
            return "Die Stunde ist in \(count) Abschnitte geteilt."
        }
    }

    // MARK: Antworten aus echten Daten

    static func answer(_ query: AssistantQuery, model: AppModel) -> String {
        let today = model.today
        switch query {
        case .today:
            var lines = dayLines(today, model: model)
            let overdue = model.openReminders.filter { $0.isOverdue(now: .now) && $0.dueDay != today }
            if !overdue.isEmpty { lines.append("Noch offen: " + overdue.prefix(5).map(\.title).joined(separator: ", ")) }
            return lines.isEmpty ? "Für heute ist nichts mehr eingetragen." : "Heute:\n" + lines.joined(separator: "\n")
        case .day(let day):
            let lines = dayLines(day, model: model)
            let name = GermanText.relative(day, today: today)
            return lines.isEmpty ? "\(name) ist nichts eingetragen." : "\(name):\n" + lines.joined(separator: "\n")
        case .nextAlarm:
            guard let next = model.nextAlarm() else { return "Es ist kein Wecker aktiv." }
            let day = GermanText.relative(Day(next.date), today: today)
            return "„\(next.alarm.name)“ klingelt \(day == "Heute" || day == "Morgen" ? day.lowercased() : "am \(day)") um \(TimeOfDay(next.date).text) Uhr."
        case .nextTherapy:
            guard model.settings.therapyEnabled else { return "Das Therapiemodul ist ausgeschaltet." }
            guard let next = model.nextTherapy() else { return "Es ist kein Therapietermin geplant." }
            return "Nächster Termin: \(GermanText.long(next.day)), \(next.session.timeText)."
        case .freeSlots(let day):
            let now = TimeOfDay(.now).minutes
            let slots = PlannerLogic.freeSlots(model.events(on: day), from: day == today ? max(480, now) : 480)
            return slots.isEmpty ? "Zwischen 8 und 21 Uhr ist kein Zeitfenster ab 30 Minuten frei." : "Frei: " + slots.map(\.text).joined(separator: ", ")
        case .shopping:
            let open = model.shoppingLists.filter { !$0.isArchived }.flatMap(\.openItems)
            return open.isEmpty ? "Deine Einkaufsliste ist leer." : "Noch zu kaufen: " + open.map(\.name).joined(separator: ", ")
        }
    }

    private static func dayLines(_ day: Day, model: AppModel) -> [String] {
        let calendar = model.workCalendar
        var lines: [String] = []
        if let h = calendar.holiday(on: day) { lines.append("• Feiertag: \(h.name)") }
        if let v = calendar.vacation(on: day) { lines.append("• \(v.title)") }
        lines += model.events(on: day).map { "• \($0.timeText) \($0.title)" }
        lines += ReminderGrouping.sorted(model.openReminders.filter { $0.dueDay == day }, by: .due).map { "• \($0.dueTime.map { $0.text + " " } ?? "")\($0.title)" }
        lines += model.routines.filter { $0.isDue(on: day, calendar: calendar) }.map { "• Routine: \($0.name)" }
        return lines
    }
}
