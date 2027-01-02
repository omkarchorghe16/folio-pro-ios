import XCTest

/// Closing popups by a tap beside them, stars on every stock, dragging rows without a mode, and the tools of the research lists.
final class ListsAndPopupsTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor private func open(_ tab: String, _ page: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons[tab].tap()
        if let page { app.buttons[page].tap() }
        return app
    }

    @MainActor private func keep(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// The dimmed page between the status bar (its taps go to the system) and the card.
    @MainActor private func tapBesidePopup(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.085)).tap()
    }

    @MainActor private func button(_ app: XCUIApplication, startingWith text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    /// Holds the first row, then drags it below the second; no Reorder button.
    @MainActor private func dragBelow(_ first: XCUIElement, _ second: XCUIElement) {
        let from = first.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        let to = second.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.8))
        from.press(forDuration: 1, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.5)
    }

    @MainActor func testATapBesideAPopupClosesItAndAsksBeforeTypedTextIsLost() {
        let app = open("More", "Notes")
        XCTAssertTrue(app.staticTexts["Demo note"].waitForExistence(timeout: 5))
        app.buttons["Add note"].tap()
        let title = app.textFields["Title"]
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        app.staticTexts["Add note"].firstMatch.tap()
        XCTAssertTrue(title.exists, "a tap on the card keeps it open")
        tapBesidePopup(app)
        XCTAssertTrue(title.waitForNonExistence(timeout: 3))

        app.buttons["Add note"].tap()
        title.tap()
        title.typeText("Half a thought")
        tapBesidePopup(app)
        XCTAssertTrue(app.staticTexts["Discard your changes?"].waitForExistence(timeout: 3))
        keep(app, "discard")
        tapBesidePopup(app)
        XCTAssertTrue(app.staticTexts["Discard your changes?"].waitForNonExistence(timeout: 3))
        XCTAssertEqual(title.value as? String, "Half a thought", "a tap beside the question is a Cancel")
    }

    @MainActor func testAnyStockCanBeStarred() {
        let app = open("Watchlists")
        button(app, startingWith: "Long list,").tap()
        let star = app.buttons["Add DEMO1 to favorites"]
        XCTAssertTrue(star.waitForExistence(timeout: 5))
        star.tap()
        XCTAssertTrue(app.buttons["Remove DEMO1 from favorites"].waitForExistence(timeout: 3))
        keep(app, "watchlist-stars")

        app.tabBars.buttons["Search"].tap()
        let field = app.searchFields["Ticker or company"]
        field.tap()
        field.typeText("ccc")
        let search = app.buttons["Add CCC to favorites"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        XCTAssertTrue(app.staticTexts["Add CCC"].waitForExistence(timeout: 5), "a stock in no list asks for one")
        XCTAssertTrue(app.staticTexts["A favorite belongs to a watchlist. Pick one, and the star is set too."].exists)
        keep(app, "star-asks")
        tapBesidePopup(app)
        XCTAssertTrue(app.staticTexts["Add CCC"].waitForNonExistence(timeout: 3))
        button(app, startingWith: "CCC").tap()
        XCTAssertTrue(app.navigationBars["CCC"].buttons["Add CCC to favorites"].waitForExistence(timeout: 5))
        keep(app, "stock-star")
    }

    @MainActor func testASectorIsFoundAndDraggedWithoutAMode() {
        let app = open("Research", "Sectors")
        app.buttons["All"].tap()
        let first = app.buttons["Agriculture & Fertilizers"], second = app.buttons["Banks"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertLessThan(first.frame.minY, second.frame.minY)
        dragBelow(first, second)
        let moved = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in first.frame.minY > second.frame.minY }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [moved], timeout: 5), .completed)
        keep(app, "sectors-dragged")
        app.searchFields["Sector"].tap()
        app.searchFields["Sector"].typeText("bank")
        XCTAssertTrue(first.waitForNonExistence(timeout: 3) && second.exists)
        second.tap()
        app.buttons["Industries of this sector"].tap()
        XCTAssertTrue(button(app, startingWith: "Example industry").waitForExistence(timeout: 5))
        keep(app, "industries")
        button(app, startingWith: "Example industry").tap()
        XCTAssertTrue(app.navigationBars["Example industry"].waitForExistence(timeout: 5))
    }

    @MainActor func testFundsKeepAnOrderOfTheirOwn() {
        let app = open("Research", "Mutual Funds")
        button(app, startingWith: "Flexi Cap").tap()
        let first = button(app, startingWith: "Demo Flexi Cap Fund"), second = button(app, startingWith: "Demo Value Fund")
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        app.buttons["Sort"].tap()
        app.buttons["My order"].tap()
        XCTAssertTrue(app.buttons["Reorder"].waitForExistence(timeout: 5))
        dragBelow(first, second)
        let moved = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in first.frame.minY > second.frame.minY }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [moved], timeout: 5), .completed)
        keep(app, "funds")
    }

    @MainActor func testACoinIsAddedAndEtfsAreSorted() {
        let app = open("Research", "Crypto")
        XCTAssertTrue(button(app, startingWith: "Layer 1").waitForExistence(timeout: 5))
        app.buttons["Add"].tap()
        app.buttons["Add a coin"].tap()
        XCTAssertTrue(app.textFields["Ticker, such as BTC"].waitForExistence(timeout: 3))
        app.buttons["Add"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Enter the coin's ticker."].waitForExistence(timeout: 3))
        keep(app, "add-coin")
        tapBesidePopup(app)
        XCTAssertTrue(app.textFields["Ticker, such as BTC"].waitForNonExistence(timeout: 3))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["ETFs"].tap()
        let type = button(app, startingWith: "Broad market, 2 ETFs")
        XCTAssertTrue(type.waitForExistence(timeout: 5))
        type.tap()
        XCTAssertTrue(app.buttons["Sort"].waitForExistence(timeout: 5))
        app.buttons["Sort"].tap()
        XCTAssertTrue(app.buttons["My order"].waitForExistence(timeout: 3))
        keep(app, "etf-sort")
    }

    /// The marks themselves are colours, so the pictures are looked at.
    @MainActor func testTheWordBeingReadIsMarked() {
        let app = open("Research", "Sectors")
        app.buttons["All"].tap()
        app.buttons["Banks"].tap()
        XCTAssertTrue(app.buttons["Listen"].waitForExistence(timeout: 5))
        app.buttons["Listen"].tap()
        for part in 1...6 {
            Thread.sleep(forTimeInterval: 3)
            keep(app, "listen-\(part)")
        }
        app.buttons["Stop"].tap()
        for part in 1...3 {
            app.swipeUp()
            keep(app, "colours-\(part)")
        }
    }
}
