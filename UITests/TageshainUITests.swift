import XCTest

final class TageshainUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ arguments: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"] + arguments
        app.launch()
        return app
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.8) // Übergänge ausklingen lassen
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func tab(_ app: XCUIApplication, _ name: String) {
        // Beim Scrollen verkleinert iOS die Leiste; Zurückscrollen klappt sie wieder auf.
        if !app.tabBars.buttons[name].firstMatch.waitForExistence(timeout: 2) { app.swipeDown() }
        app.tabBars.buttons[name].firstMatch.tap()
    }

    func testOnboardingAndCreateReminder() {
        let app = launch()
        XCTAssertTrue(app.buttons["skip"].waitForExistence(timeout: 20))
        shot("01-onboarding")
        app.buttons["skip"].tap()
        tab(app, "Listen")
        app.buttons["add"].firstMatch.tap()
        let title = app.textFields["title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        title.typeText("Testaufgabe")
        app.buttons["save"].tap()
        XCTAssertTrue(app.staticTexts["Testaufgabe"].waitForExistence(timeout: 10))
        app.buttons["Testaufgabe erledigen"].tap()
        XCTAssertTrue(app.staticTexts["Testaufgabe"].waitForNonExistence(timeout: 10))
    }

    func testMainScreens() {
        let app = launch("-demo")
        XCTAssertTrue(app.tabBars.buttons["Heute"].waitForExistence(timeout: 20))
        shot("02-heute")
        tab(app, "Planung"); shot("03-planung")
        app.buttons["Tag"].firstMatch.tap(); shot("03b-tag")
        app.buttons["Monat"].tap(); shot("04-monat")
        tab(app, "Wecker"); shot("05-wecker")
        app.buttons["Timer"].firstMatch.tap(); shot("06-timer")
        tab(app, "Listen"); shot("07-listen")
        app.buttons["Einkauf"].firstMatch.tap(); shot("08-einkauf")
        tab(app, "Mehr"); shot("09-mehr")
        app.staticTexts["Erscheinungsbild"].tap()
        XCTAssertTrue(app.buttons["Abendruhe"].waitForExistence(timeout: 10))
        shot("10-design")
    }

    /// Startseite direkt an der Karte und in den Einstellungen umbauen.
    func testCustomizeDashboard() {
        let app = launch("-demo")
        let tile = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Mein Tag'")).firstMatch
        XCTAssertTrue(app.staticTexts["Mein Tag"].firstMatch.waitForExistence(timeout: 20))
        app.staticTexts["Mein Tag"].firstMatch.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Halbe Breite"].waitForExistence(timeout: 5))
        shot("70-karte-menue")
        app.buttons["Halbe Breite"].tap()
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        app.buttons["Startseite anpassen"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Kopfbereich"].waitForExistence(timeout: 10))
        app.swipeUp()
        shot("71-anpassen")
        let hide = app.buttons["Schnellaktionen ausblenden"]
        for _ in 0..<4 where !hide.isHittable { app.swipeUp(velocity: .slow) }
        hide.tap()
        app.buttons["Fertig"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Timer hinzufügen"].waitForNonExistence(timeout: 5))
        shot("72-startseite")
        app.swipeUp(); shot("73-startseite-unten")
    }

    /// Das Tageszeit-Design lässt sich mit dem Regler durch den Tag schieben.
    func testDaytimeTheme() {
        let app = launch("-demo")
        XCTAssertTrue(app.tabBars.buttons["Mehr"].waitForExistence(timeout: 20))
        tab(app, "Mehr")
        app.staticTexts["Erscheinungsbild"].tap()
        let slider = app.sliders["Vorschau der Uhrzeit"]
        for _ in 0..<6 where !(slider.exists && slider.isHittable) { app.swipeUp(velocity: .slow) }
        for (name, position) in [("80-morgen", 0.3), ("81-mittag", 0.55), ("82-abend", 0.8), ("83-nacht", 0.97)] {
            slider.adjust(toNormalizedSliderPosition: position); shot(name)
        }
        app.buttons["Zurück zu jetzt"].tap()
        XCTAssertTrue(app.buttons["Zurück zu jetzt"].waitForNonExistence(timeout: 5))
    }

    /// Eine Ortsregel mit Zeitfenster fragt nacheinander nach „Beim Verwenden“ und „Immer“.
    func testLocationAlways() {
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .location)
        app.launchArguments = ["-uitest", "-demo"]
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(app.tabBars.buttons["Mehr"].waitForExistence(timeout: 20))
        tab(app, "Mehr")
        app.staticTexts["Orte"].tap()
        XCTAssertTrue(app.buttons["Regel hinzufügen"].waitForExistence(timeout: 10))
        shot("90-orte")
        app.buttons["Regel hinzufügen"].tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Pflanzen")
        app.swipeUp()
        app.switches["Zeitfenster"].switches.firstMatch.tap()
        shot("91-ortsregel")
        app.buttons["save"].tap()
        for _ in 0..<4 {
            let alert = springboard.alerts.firstMatch
            guard alert.waitForExistence(timeout: 8) else { break }
            shot("92-frage")
            let choices = ["Beim Verwenden der App erlauben", "In „Immer“ ändern", "Immer erlauben", "Erlauben"]
            let button = choices.map { alert.buttons[$0] }.first { $0.exists } ?? alert.buttons.element(boundBy: 1)
            button.tap()
            Thread.sleep(forTimeInterval: 0.8)
        }
        XCTAssertTrue(app.staticTexts["Standort, Immer"].waitForExistence(timeout: 10))
        shot("93-immer")
    }

    func testTherapyPlanner() {
        let app = launch("-demo")
        XCTAssertTrue(app.tabBars.buttons["Mehr"].waitForExistence(timeout: 20))
        tab(app, "Mehr")
        app.staticTexts["Therapie"].firstMatch.tap()
        app.staticTexts["Therapie"].firstMatch.waitForExistence(timeout: 5) ? app.cells.staticTexts["Therapie"].firstMatch.tap() : XCTFail("Kein Termin")
        XCTAssertTrue(app.buttons["Zeit einteilen"].waitForExistence(timeout: 10))
        app.buttons["Zeit einteilen"].tap()
        XCTAssertTrue(app.staticTexts["Ankommen"].waitForExistence(timeout: 10))
        shot("11-kreisplaner")
        let handle = app.descendants(matching: .any)["Ende von Ankommen"].firstMatch
        XCTAssertEqual(handle.value as? String, "10 Minuten")
        let grip = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        grip.press(forDuration: 0.1, thenDragTo: grip.withOffset(CGVector(dx: 16, dy: 60)))
        XCTAssertNotEqual(handle.value as? String, "10 Minuten")
        shot("11b-kreis-verschoben")
        app.buttons["save"].tap()
        app.buttons["Stunde starten"].tap()
        XCTAssertTrue(app.staticTexts["Danach: Gespräch"].waitForExistence(timeout: 10))
        shot("12-live-therapie")
    }

    /// Ein neuer Termin übernimmt die gemeinsame Einteilung sofort.
    func testNewTherapyUsesSharedPlan() {
        let app = launch("-demo")
        XCTAssertTrue(app.tabBars.buttons["Mehr"].waitForExistence(timeout: 20))
        tab(app, "Mehr")
        app.staticTexts["Therapie"].firstMatch.tap()
        XCTAssertTrue(app.buttons["add"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["add"].firstMatch.tap()
        let title = app.textFields["title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        title.typeText(" Neu")
        app.buttons["save"].tap()
        let row = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Neu'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Gespräch'")).firstMatch.waitForExistence(timeout: 10))
        shot("13-neuer-termin")
        app.buttons["Zeit einteilen"].tap()
        XCTAssertTrue(app.switches["Für alle Therapien übernehmen"].firstMatch.waitForExistence(timeout: 10))
        shot("14-neuer-termin-planer")
    }

    func testMoments() {
        let app = launch("-demo")
        XCTAssertTrue(app.tabBars.buttons["Mehr"].waitForExistence(timeout: 20))
        tab(app, "Mehr")
        app.staticTexts["Vorfreude"].firstMatch.tap()
        app.buttons["add"].firstMatch.tap()
        let title = app.textFields["title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        title.typeText("Sommerfest")
        app.buttons["save"].tap()
        XCTAssertTrue(app.buttons["Sommerfest, Noch 7 Tage"].waitForExistence(timeout: 10))
        shot("20-vorfreude")
        app.navigationBars.buttons.firstMatch.tap()
        app.staticTexts["Mein Hain"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Diese Woche"].waitForExistence(timeout: 10))
        app.buttons["Vorherige Woche"].tap()
        XCTAssertTrue(app.staticTexts["Letzte Woche"].waitForExistence(timeout: 10))
        shot("21-hain")
        app.buttons["Schließen"].firstMatch.tap()
        app.staticTexts["Atempause"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Beginnen"].waitForExistence(timeout: 10))
        shot("22-atempause")
        app.buttons["Beginnen"].tap()
        XCTAssertTrue(app.staticTexts["Ausatmen"].waitForExistence(timeout: 15))
        shot("23-atempause-laeuft")
        app.buttons["Beenden"].tap()
        XCTAssertTrue(app.buttons["Beginnen"].waitForExistence(timeout: 10))
    }

    /// Ein neues Vorhaben anlegen und ein strenges durch Gedrückthalten bestätigen.
    func testCommitments() {
        let app = launch("-demo")
        XCTAssertTrue(app.tabBars.buttons["Mehr"].waitForExistence(timeout: 20))
        tab(app, "Mehr")
        app.staticTexts["Dranbleiben"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Duschen"].waitForExistence(timeout: 10))
        shot("30-dranbleiben")
        app.buttons["add"].firstMatch.tap()
        let title = app.textFields["title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        title.typeText("Wasser trinken")
        shot("31-vorhaben-neu")
        app.buttons["save"].tap()
        XCTAssertTrue(app.staticTexts["Wasser trinken"].waitForExistence(timeout: 10))
        tab(app, "Heute")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Duschen'")).firstMatch
        for _ in 0..<8 where !(row.exists && row.isHittable && row.frame.maxY < app.frame.height - 110) { app.swipeUp(velocity: .slow) }
        shot("32-heute-dranbleiben")
        row.tap()
        let hold = app.buttons["hold"]
        XCTAssertTrue(hold.waitForExistence(timeout: 10))
        shot("33-bestaetigen")
        hold.press(forDuration: 1)
        XCTAssertTrue(hold.exists, "Zu kurzes Halten darf nicht bestätigen")
        hold.press(forDuration: 3.6)
        XCTAssertTrue(hold.waitForNonExistence(timeout: 5))
        shot("34-geschafft")
    }

    func testTimelineAndAlarm() {
        let app = launch("-demo")
        XCTAssertTrue(app.tabBars.buttons["Planung"].waitForExistence(timeout: 20))
        tab(app, "Planung")
        XCTAssertTrue(app.buttons["Tage zeigen"].waitForExistence(timeout: 10))
        app.swipeDown(); shot("40-zeitleiste-frueher")
        app.swipeUp(); app.swipeUp(); shot("41-zeitleiste-spaeter")
        app.buttons["Tage zeigen"].tap(); shot("42-tage")
        app.buttons["Zu jetzt springen"].tap()
        XCTAssertTrue(app.buttons["Tage zeigen"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Heute"].waitForExistence(timeout: 5), "Die Zeitleiste muss wieder bei heute stehen")
        shot("43-jetzt")
        tab(app, "Wecker")
        app.buttons["add"].firstMatch.tap()
        XCTAssertTrue(app.textFields["title"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        shot("44-wecker-neu")
        let hours = app.descendants(matching: .any)["wheel-hour"].firstMatch
        XCTAssertEqual(hours.value as? String, "7 Uhr")
        hours.swipeUp(velocity: .slow)
        shot("44b-wecker-gedreht")
        for _ in 0..<40 where hours.value as? String != "21 Uhr" { hours.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: 0, dy: 40)).tap(); Thread.sleep(forTimeInterval: 0.4) }
        XCTAssertEqual(hours.value as? String, "21 Uhr")
        shot("45-wecker-abend")
        app.buttons["save"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Klingelt in'")).firstMatch.waitForExistence(timeout: 5) || app.otherElements.matching(NSPredicate(format: "label CONTAINS 'Klingelt in'")).firstMatch.exists)
        shot("46-wecker-gesichert")
    }

    func testStudio() {
        let app = launch("-demo")
        XCTAssertTrue(app.tabBars.buttons["Mehr"].waitForExistence(timeout: 20))
        tab(app, "Mehr")
        app.staticTexts["Widget-Werkstatt"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Entwurf Konzertabend"].waitForExistence(timeout: 10))
        shot("50-werkstatt")
        app.buttons["Entwurf Abendhimmel"].tap()
        XCTAssertTrue(app.textFields["title"].waitForExistence(timeout: 10))
        shot("51-entwurf")
        app.buttons["Mittel"].firstMatch.tap(); shot("52-entwurf-mittel")
        app.buttons["Groß"].firstMatch.tap(); shot("53-entwurf-gross")
        app.buttons["Sperre"].firstMatch.tap(); shot("53b-entwurf-sperre")
        app.buttons["save"].tap()
        XCTAssertTrue(app.staticTexts["Deine Entwürfe"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == 'Entwurf Abendhimmel'")).count, 2)
        shot("54-werkstatt-danach")
        for _ in 0..<5 { app.swipeUp() }
        shot("55-werkstatt-unten")
    }

    /// Echte Mitteilung im Simulator: antippen zeigt die Vorschau, von dort geht es zum Eintrag.
    func testNotificationTap() {
        let app = launch("-demo", "-notify")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons.element(boundBy: 1)
        if allow.waitForExistence(timeout: 10) { allow.tap() }
        Thread.sleep(forTimeInterval: 2)
        XCUIDevice.shared.press(.home)
        // Nur die Mitteilung selbst: Ein Widget auf dem Startbildschirm zeigt denselben Titel und führt in die Planung.
        let banner = springboard.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'NotificationShortLookView' AND label CONTAINS 'Fenster schließen'")).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 90))
        shot("60-mitteilung")
        banner.tap()
        XCTAssertTrue(app.buttons["Erledigen"].waitForExistence(timeout: 15))
        shot("61-vorschau")
        app.buttons["Öffnen"].tap()
        XCTAssertTrue(app.textFields["title"].waitForExistence(timeout: 10))
        shot("62-geoeffnet")
    }

    func testOnboardingPages() {
        let app = launch()
        XCTAssertTrue(app.buttons["Los geht’s"].waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1.5)
        shot("23b-willkommen")
        app.buttons["Los geht’s"].tap()
        XCTAssertTrue(app.staticTexts["Erzähl mir von dir"].waitForExistence(timeout: 10))
        shot("24-einfuehrung-2")
        app.buttons["Weiter"].tap()
        XCTAssertTrue(app.staticTexts["Mach es zu deinem"].waitForExistence(timeout: 10))
        shot("25-einfuehrung-3")
        app.buttons["Fertig"].tap()
        XCTAssertTrue(app.tabBars.buttons["Heute"].waitForExistence(timeout: 10))
        app.swipeUp(); app.swipeUp()
        shot("26-heute-unten")
    }
}
