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

    /// Öffnet das zentrale Plus und wählt eine Art aus.
    private func add(_ app: XCUIApplication, _ kind: String) {
        app.buttons["add"].firstMatch.tap()
        let button = app.buttons["add-\(kind)"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
    }

    func testOnboardingAndCreateReminder() {
        let app = launch()
        XCTAssertTrue(app.buttons["skip"].waitForExistence(timeout: 20))
        shot("01-onboarding")
        app.buttons["skip"].tap()
        tab(app, "Listen")
        add(app, "reminder")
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
        reveal(app, app.staticTexts["Erscheinungsbild"]).tap()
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
        let entry = app.staticTexts["Erscheinungsbild"], page = app.navigationBars["Erscheinungsbild"]
        reveal(app, entry).tap()
        // Auf langsamen Macs kann der Tipp während des Ausrollens verloren gehen oder die Seite spät erscheinen.
        // Ohne Abwarten wischt die Schleife unten dann auf der falschen Seite oder über den Regler hinweg.
        if !page.waitForExistence(timeout: 5) { reveal(app, entry).tap() }
        XCTAssertTrue(page.waitForExistence(timeout: 10), "Die Seite Erscheinungsbild hat sich nicht geöffnet")
        let slider = app.sliders["Vorschau der Uhrzeit"]
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "Der Regler für die Uhrzeit fehlt")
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
        XCTAssertTrue(app.buttons["save"].waitForNonExistence(timeout: 10))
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
        // Im Wecker-Bereich legt das Plus ohne Umweg einen Wecker an.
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
        XCTAssertTrue(app.staticTexts["Wie viel möchtest du?"].waitForExistence(timeout: 10))
        shot("23c-umfang")
        app.buttons["Weiter"].tap()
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

    /// Einfacher Modus: in der Einrichtung wählen, etwas eintragen, abhaken, wieder ausschalten.
    func testSimpleMode() {
        let app = launch()
        XCTAssertTrue(app.buttons["Los geht’s"].waitForExistence(timeout: 20))
        app.buttons["Los geht’s"].tap()
        XCTAssertTrue(app.buttons["mode-simple"].waitForExistence(timeout: 10))
        app.buttons["mode-simple"].tap()
        shot("100-einfach-waehlen")
        app.buttons["Weiter"].tap()
        XCTAssertTrue(app.staticTexts["Erzähl mir von dir"].waitForExistence(timeout: 10))
        shot("101-einfach-angaben")
        app.buttons["Weiter"].tap()
        app.buttons["Fertig"].tap()
        XCTAssertTrue(app.staticTexts["Nichts geplant"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.tabBars.buttons["Planung"].exists)
        shot("102-einfach-leer")
        app.buttons["add"].firstMatch.tap()
        XCTAssertTrue(app.buttons["add-reminder"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["add-routine"].exists)
        shot("103-einfach-plus")
        app.buttons["add-reminder"].tap()
        let title = app.textFields["title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        title.typeText("Tabletten")
        XCTAssertFalse(app.staticTexts["Unteraufgaben"].exists)
        shot("104-einfach-formular")
        app.buttons["save"].tap()
        XCTAssertTrue(app.buttons["Tabletten erledigen"].waitForExistence(timeout: 10))
        shot("105-einfach-eintrag")
        app.buttons["Tabletten erledigen"].tap()
        XCTAssertTrue(app.buttons["Tabletten wieder öffnen"].waitForExistence(timeout: 10))
        tab(app, "Mehr")
        shot("106-einfach-mehr")
        let toggle = app.switches["simple-mode"]
        for _ in 0..<4 where !(toggle.exists && toggle.isHittable) { app.swipeUp() }
        toggle.switches.firstMatch.tap()
        XCTAssertTrue(app.tabBars.buttons["Planung"].waitForExistence(timeout: 10))
    }

    /// Gefüllter Tag im einfachen Modus.
    func testSimpleDay() {
        let app = launch("-demo", "-simple")
        XCTAssertTrue(app.buttons["Einen Tag weiter"].waitForExistence(timeout: 20))
        shot("107-einfach-tag")
        app.swipeUp(); shot("108-einfach-tag-unten")
        app.swipeDown(); app.swipeDown()
        app.buttons["Einen Tag weiter"].tap()
        XCTAssertTrue(app.staticTexts["Morgen"].waitForExistence(timeout: 5))
        shot("109-einfach-morgen")
        tab(app, "Wecker"); shot("110-einfach-wecker")
        tab(app, "Listen"); shot("111-einfach-listen")
    }

    /// Ein Plus für alles, in jedem Bereich an derselben Stelle.
    func testAddPanel() {
        let app = launch("-demo")
        for name in ["Heute", "Planung", "Listen"] {
            XCTAssertTrue(app.tabBars.buttons[name].waitForExistence(timeout: 20))
            tab(app, name)
            app.buttons["add"].firstMatch.tap()
            XCTAssertTrue(app.buttons["add-therapy"].waitForExistence(timeout: 10))
            shot("120-plus-\(name)")
            app.buttons["close-add"].tap()
            XCTAssertTrue(app.buttons["add-therapy"].waitForNonExistence(timeout: 5))
        }
        tab(app, "Heute")
        for kind in ["event", "shopping", "therapy", "departure", "storedThing"] {
            add(app, kind)
            XCTAssertTrue(app.descendants(matching: .any)["title"].firstMatch.waitForExistence(timeout: 10), kind)
            app.buttons["Abbrechen"].firstMatch.tap()
            XCTAssertTrue(app.buttons["save"].waitForNonExistence(timeout: 5))
        }
    }

    /// Scrollt, bis ein weiter unten liegender Eintrag erreichbar ist.
    private func reveal(_ app: XCUIApplication, _ element: XCUIElement) -> XCUIElement {
        for _ in 0..<5 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        return element
    }

    /// In Wecker und Timer öffnet das Plus sofort das passende Formular.
    func testDirectAdd() {
        let app = launch("-demo")
        XCTAssertTrue(app.tabBars.buttons["Wecker"].waitForExistence(timeout: 20))
        tab(app, "Wecker")
        app.buttons["add"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["wheel-hour"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["add-reminder"].exists)
        app.buttons["Abbrechen"].firstMatch.tap()
        XCTAssertTrue(app.buttons["save"].waitForNonExistence(timeout: 5))
        app.buttons["Timer"].firstMatch.tap()
        app.buttons["add"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars.buttons["Abbrechen"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["add-reminder"].exists)
        shot("121-timer-direkt")
    }

    /// Von der Zeitleiste auf Heute in die große Zeitleiste, auch wenn dort zuletzt der Monat offen war.
    func testTodayTimeline() {
        let app = launch("-demo", "-store")
        let card = app.buttons["today-timeline"]
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        shot("170-heute-zeitleiste")
        tab(app, "Planung")
        app.buttons["Monat"].firstMatch.tap()
        tab(app, "Heute")
        card.tap()
        XCTAssertTrue(app.buttons["Tage zeigen"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Heute"].waitForExistence(timeout: 5))
        shot("171-gesprungen")
        tab(app, "Heute")
        app.swipeUp(); shot("172-heute-unten")
        app.swipeUp(); shot("173-heute-ganz-unten")
    }

    /// Wasserwaage messen, sichern, vergleichen, löschen; dazu die kleineren Werkzeuge.
    func testToolbox() {
        let app = launch("-demo")
        XCTAssertTrue(app.tabBars.buttons["Mehr"].waitForExistence(timeout: 20))
        tab(app, "Mehr")
        reveal(app, app.staticTexts["Werkzeugkasten"].firstMatch).tap()
        XCTAssertTrue(app.buttons["tool-level"].waitForExistence(timeout: 10))
        shot("180-werkzeugkasten")
        app.buttons["tool-level"].tap()
        XCTAssertTrue(app.staticTexts["level-value"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["level-value"].label, "1,3°")
        shot("181-wasserwaage")
        app.buttons["Nullpunkt"].tap()
        XCTAssertEqual(app.staticTexts["level-value"].label, "0,0°")
        app.buttons["Zurücksetzen"].tap()
        app.buttons["save-reading"].tap()
        let title = app.textFields["title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap(); title.typeText("Waschmaschine")
        app.textFields["place"].tap(); app.textFields["place"].typeText("Bad")
        shot("182-messung-sichern")
        app.buttons["save"].tap()
        let saved = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Waschmaschine' AND label CONTAINS 'Bad'")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 10))
        for _ in 0..<3 where !saved.isHittable { app.swipeUp(velocity: .slow) }
        shot("183-messungen")
        saved.tap()
        let compare = app.buttons["Jetzt damit vergleichen"]
        for _ in 0..<4 where !(compare.exists && compare.isHittable) { app.swipeUp(velocity: .slow) }
        compare.tap()
        XCTAssertTrue(compare.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["level-value"].label, "0,0°")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["tool-ruler"].tap()
        XCTAssertTrue(app.staticTexts["ruler-value"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["ruler-value"].label, "5,0 cm")
        shot("184-lineal")
        app.buttons["Abgleichen"].tap()
        XCTAssertTrue(app.buttons["save"].waitForExistence(timeout: 10)); shot("185-abgleich")
        app.buttons["Abbrechen"].firstMatch.tap()
        XCTAssertTrue(app.buttons["save"].waitForNonExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["tool-counters"].tap()
        XCTAssertTrue(app.buttons["Gläser Wasser erhöhen"].waitForExistence(timeout: 10))
        app.buttons["Gläser Wasser erhöhen"].tap()
        XCTAssertEqual(app.staticTexts["counter-value"].value as? String, "4")
        shot("186-zaehler")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["tool-money"].tap()
        let amount = app.textFields.firstMatch
        XCTAssertTrue(amount.waitForExistence(timeout: 10))
        amount.tap(); amount.typeText("47,50")
        XCTAssertTrue(app.staticTexts["money-result"].label.hasPrefix("23,75"))
        app.buttons["Fertig"].firstMatch.tap()
        shot("187-teilen")
        app.buttons["Vergleichen"].firstMatch.tap(); shot("188-vergleichen")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["tool-decision"].tap()
        app.buttons["Ja oder nein"].tap()
        app.buttons["Entscheiden"].tap()
        XCTAssertTrue(app.staticTexts["So machst du es."].waitForExistence(timeout: 15))
        XCTAssertTrue(["Ja", "Nein"].contains(app.staticTexts["decision"].label))
        shot("189-entscheider")
    }

    /// Bildausschnitt in der Live-Vorschau verschieben, vergrößern und sichern.
    func testPhotoCrop() {
        let app = launch("-demo")
        XCTAssertTrue(app.tabBars.buttons["Mehr"].waitForExistence(timeout: 20))
        tab(app, "Mehr")
        let studio = app.staticTexts["Widget-Werkstatt"].firstMatch
        for _ in 0..<4 where !studio.isHittable { app.swipeUp(velocity: .slow) }
        studio.tap()
        XCTAssertTrue(app.buttons["Entwurf Konzertabend"].waitForExistence(timeout: 10))
        app.buttons["Entwurf Konzertabend"].tap()
        let crop = app.buttons["Bild zuschneiden"]
        XCTAssertTrue(app.textFields["title"].waitForExistence(timeout: 10))
        for _ in 0..<6 where !(crop.exists && crop.isHittable) { app.swipeUp(velocity: .slow) }
        crop.tap()
        let area = app.descendants(matching: .any)["crop-area"].firstMatch
        XCTAssertTrue(area.waitForExistence(timeout: 10))
        shot("130-zuschneiden")
        app.sliders["zoom"].adjust(toNormalizedSliderPosition: 0.4)
        let start = area.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 60, dy: 50)))
        let moved = area.value as? String
        XCTAssertNotEqual(moved, "50 Prozent waagerecht, 50 Prozent senkrecht")
        shot("131-zugeschnitten")
        app.buttons["Mittel"].firstMatch.tap(); shot("132-zugeschnitten-mittel")
        app.buttons["crop-save"].tap()
        XCTAssertTrue(app.buttons["save"].waitForExistence(timeout: 10))
        app.buttons["save"].tap()
        shot("133-entwurf-gesichert")
        // Erneut geöffnet steht derselbe Ausschnitt da.
        app.buttons["Entwurf Konzertabend"].tap()
        XCTAssertTrue(app.textFields["title"].waitForExistence(timeout: 10))
        for _ in 0..<6 where !(crop.exists && crop.isHittable) { app.swipeUp(velocity: .slow) }
        crop.tap()
        XCTAssertTrue(area.waitForExistence(timeout: 10))
        XCTAssertEqual(area.value as? String, moved)
    }

    /// Losgehen, Zuletzt gemacht und Wo liegt’s?
    func testPractical() {
        let app = launch("-demo")
        XCTAssertTrue(app.tabBars.buttons["Mehr"].waitForExistence(timeout: 20))
        func open(_ name: String) {
            let row = app.staticTexts[name].firstMatch
            for _ in 0..<4 where !(row.exists && row.isHittable) { app.swipeUp(velocity: .slow) }
            row.tap()
        }
        tab(app, "Mehr")
        open("Losgehen")
        XCTAssertTrue(app.staticTexts["Zahnarzt"].waitForExistence(timeout: 10))
        app.staticTexts["Zahnarzt"].tap()
        let step = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Duschen'")).firstMatch
        XCTAssertTrue(step.waitForExistence(timeout: 10))
        shot("140-losgehen")
        step.tap()
        XCTAssertEqual(step.value as? String, "Erledigt")
        app.buttons["Bearbeiten"].firstMatch.tap()
        XCTAssertTrue(app.textFields["title"].waitForExistence(timeout: 10))
        shot("141-losgehen-bearbeiten")
        app.buttons["Abbrechen"].firstMatch.tap()
        XCTAssertTrue(app.buttons["save"].waitForNonExistence(timeout: 5))
        app.buttons["Schließen"].firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        open("Zuletzt gemacht")
        let done = app.buttons["Bettwäsche gewechselt, heute gemacht"]
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        shot("142-zuletzt")
        done.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Bettwäsche gewechselt' AND label CONTAINS 'Heute'")).firstMatch.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        open("Wo liegt’s?")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Reisepass'")).firstMatch.waitForExistence(timeout: 10))
        shot("143-wo-liegts")
        app.buttons["add"].firstMatch.tap()
        let title = app.textFields["title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap(); title.typeText("Akkuschrauber")
        app.textFields["place"].tap(); app.textFields["place"].typeText("Keller")
        app.buttons["save"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Akkuschrauber' AND label CONTAINS 'Keller'")).firstMatch.waitForExistence(timeout: 10))
    }

    /// Abendblick: offene Aufgabe verschieben, passenden Wecker stellen, Tag abschließen.
    func testEvening() {
        let app = launch("-demo")
        XCTAssertTrue(app.tabBars.buttons["Mehr"].waitForExistence(timeout: 20))
        tab(app, "Mehr")
        let row = app.staticTexts["Abendblick"].firstMatch
        for _ in 0..<4 where !(row.exists && row.isHittable) { app.swipeUp(velocity: .slow) }
        row.tap()
        let move = app.buttons["Unterlagen abgeben auf morgen verschieben"]
        XCTAssertTrue(move.waitForExistence(timeout: 10))
        shot("150-abendblick")
        move.tap()
        XCTAssertTrue(move.waitForNonExistence(timeout: 5))
        let done = app.buttons["evening-done"]
        for _ in 0..<4 where !done.isHittable { app.swipeUp(velocity: .slow) }
        shot("151-abendblick-unten")
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
    }

    /// Die Begrüßung verschwindet von selbst und gibt die App frei.
    func testLaunchAnimation() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-demo", "-launch"]
        app.launch()
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = "160-start"; a.lifetime = .keepAlways; add(a)
        XCTAssertTrue(app.descendants(matching: .any)["launch"].firstMatch.waitForNonExistence(timeout: 10))
        app.buttons["add"].firstMatch.tap()
        XCTAssertTrue(app.buttons["add-reminder"].waitForExistence(timeout: 10))
    }

    /// Begrüßungen lassen sich in den Einstellungen ansehen und geben die Seite danach wieder frei.
    func testSceneGallery() {
        let app = launch("-demo")
        XCTAssertTrue(app.tabBars.buttons["Mehr"].waitForExistence(timeout: 20))
        tab(app, "Mehr")
        let entry = app.staticTexts["Erscheinungsbild"], page = app.navigationBars["Erscheinungsbild"]
        reveal(app, entry).tap()
        if !page.waitForExistence(timeout: 5) { reveal(app, entry).tap() }
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        reveal(app, app.staticTexts["Begrüßungen ansehen"]).tap()
        XCTAssertTrue(app.navigationBars["Begrüßungen"].waitForExistence(timeout: 10))
        shot("161-begruessungen")
        for name in ["blueHour-mist", "sunrise-balloons", "noon-sunbeams", "sunset-lanterns", "night-aurora"] {
            let tile = app.buttons["scene-\(name)"]
            // Die Leiste schwebt über dem unteren Rand, deshalb muss das Bild ganz darüber liegen.
            for _ in 0..<8 where !(tile.exists && tile.frame.maxY < app.frame.height * 0.85) { app.swipeUp(velocity: .slow) }
            tile.tap()
            let scene = app.descendants(matching: .any)["launch"].firstMatch
            XCTAssertTrue(scene.waitForExistence(timeout: 5), "\(name) startet nicht")
            Thread.sleep(forTimeInterval: 0.6)
            shot("162-\(name)")
            XCTAssertTrue(scene.waitForNonExistence(timeout: 10), "\(name) endet nicht")
        }
        XCTAssertTrue(app.navigationBars["Begrüßungen"].exists)
    }

    /// Begrüßung als Bild für den App Store. Läuft nur auf Wunsch: TEST_RUNNER_STORE_SCENE=<Kennung, z. B. sunrise-balloons>.
    func testStoreScene() throws {
        guard let name = ProcessInfo.processInfo.environment["STORE_SCENE"] else { throw XCTSkip("Nur für neue Store-Bilder") }
        let app = launch("-demo", "-store")
        XCTAssertTrue(app.tabBars.buttons["Mehr"].waitForExistence(timeout: 20))
        tab(app, "Mehr")
        let entry = app.staticTexts["Erscheinungsbild"], page = app.navigationBars["Erscheinungsbild"]
        reveal(app, entry).tap()
        if !page.waitForExistence(timeout: 5) { reveal(app, entry).tap() }
        reveal(app, app.staticTexts["Begrüßungen ansehen"]).tap()
        XCTAssertTrue(app.navigationBars["Begrüßungen"].waitForExistence(timeout: 10))
        let tile = app.buttons["scene-\(name)"]
        for _ in 0..<8 where !(tile.exists && tile.frame.maxY < app.frame.height * 0.85) { app.swipeUp(velocity: .slow) }
        tile.tap()
        XCTAssertTrue(app.descendants(matching: .any)["launch"].firstMatch.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)
        shot("s9-\(name)")
    }

    /// Bilder für den App Store. Läuft nur auf Wunsch: TEST_RUNNER_STORE_TZ=<Zeitzone, in der gerade Vormittag ist>.
    func testStoreScreenshots() throws {
        guard let zone = ProcessInfo.processInfo.environment["STORE_TZ"] else { throw XCTSkip("Nur für neue Store-Bilder") }
        func open(_ arguments: String...) -> XCUIApplication {
            let app = XCUIApplication()
            app.launchArguments = ["-uitest", "-demo", "-store"] + arguments
            app.launchEnvironment["TZ"] = zone
            app.launch()
            XCTAssertTrue(app.tabBars.buttons["Heute"].waitForExistence(timeout: 20))
            return app
        }
        let app = open()
        shot("s1-heute")
        app.buttons["add"].firstMatch.tap()
        XCTAssertTrue(app.buttons["add-therapy"].waitForExistence(timeout: 10)); shot("s2-plus")
        app.buttons["close-add"].tap()
        XCTAssertTrue(app.buttons["add-therapy"].waitForNonExistence(timeout: 5))
        tab(app, "Planung"); shot("s3-planung")
        tab(app, "Wecker")
        shot("s4-wecker")
        tab(app, "Listen"); app.buttons["Einkauf"].firstMatch.tap()
        app.staticTexts["Wocheneinkauf"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Brot"].firstMatch.waitForExistence(timeout: 10)); shot("s5-einkauf")
        app.navigationBars.buttons.firstMatch.tap()
        tab(app, "Mehr"); shot("s6-mehr")
        app.staticTexts["Losgehen"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Zahnarzt"].waitForExistence(timeout: 10))
        app.staticTexts["Zahnarzt"].tap()
        XCTAssertTrue(app.buttons["Bearbeiten"].firstMatch.waitForExistence(timeout: 10)); shot("s7-losgehen")
        app.terminate()
        _ = open("-simple"); shot("s8-einfach")
    }
}
