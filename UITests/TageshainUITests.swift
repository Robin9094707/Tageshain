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

    private func tab(_ app: XCUIApplication, _ name: String) { app.tabBars.buttons[name].firstMatch.tap() }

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
