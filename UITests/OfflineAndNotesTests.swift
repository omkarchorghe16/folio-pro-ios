import XCTest

/// Notes, offline use and the newer admin screens with demo data.
final class OfflineAndNotesTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor private func openMore() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["More"].tap()
        return app
    }

    @MainActor private func keep(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Goes back and waits until the screen is gone: a tap while it still slides away is ignored.
    @MainActor private func goBack(_ app: XCUIApplication, from title: String) {
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars[title].waitForNonExistence(timeout: 5))
    }

    @MainActor func testANoteIsAddedAndAToDoLineTicked() {
        let app = openMore()
        app.buttons["Notes"].tap()
        XCTAssertTrue(app.staticTexts["Demo note"].waitForExistence(timeout: 5))
        app.buttons["Add note"].tap()
        XCTAssertFalse(app.buttons["Save"].isEnabled, "nothing typed yet")
        app.textFields["Title"].tap()
        app.textFields["Title"].typeText("Typed on the phone")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Typed on the phone"].waitForExistence(timeout: 3))
        app.buttons["To-do"].tap()
        let line = app.buttons["Check the order book"]
        XCTAssertTrue(line.waitForExistence(timeout: 3))
        XCTAssertEqual(line.value as? String, "Not done")
        line.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == %@ AND value == %@", "Check the order book", "Done"))
            .firstMatch.waitForExistence(timeout: 3))
        keep(app, "notes")
    }

    @MainActor func testOfflineUseExplainsItselfAndAsksBeforeRemoving() {
        let app = openMore()
        app.buttons["Offline use"].tap()
        XCTAssertTrue(app.switches["Save once a day"].waitForExistence(timeout: 3))
        keep(app, "offline")
        app.buttons["Remove saved data"].tap()
        XCTAssertTrue(app.staticTexts["Remove the saved data?"].waitForExistence(timeout: 3))
        app.buttons["Cancel"].tap()
    }

    /// Drags the page up a little at a time, without a throw, until the row is clear of the tab bar.
    @MainActor private func bringIntoView(_ app: XCUIApplication, _ row: XCUIElement) {
        let bar = app.tabBars.firstMatch.frame.minY
        for _ in 0..<8 where !row.exists || row.frame.maxY > bar {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)),
                       withVelocity: .slow, thenHoldForDuration: 0.3)
        }
    }

    @MainActor func testAdminShowsAlertsJobsAndAIUse() {
        let app = openMore()
        app.buttons["Admin"].tap()
        // First, while its row is in view: a tap on a row that has to be scrolled to can only stop the scrolling.
        app.buttons["AI providers"].tap()
        XCTAssertTrue(app.staticTexts["12 today, 988 of 1,000 left"].waitForExistence(timeout: 3))
        keep(app, "ai-use")
        goBack(app, from: "AI providers")
        bringIntoView(app, app.buttons["Alerts"])
        app.buttons["Alerts"].tap()
        XCTAssertTrue(app.staticTexts["Alerts"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Mark all as seen"].waitForExistence(timeout: 3))
        keep(app, "alerts")
        goBack(app, from: "Alerts")
        bringIntoView(app, app.buttons["Job switches"])
        app.buttons["Job switches"].tap()
        XCTAssertTrue(app.switches.firstMatch.waitForExistence(timeout: 3))
        keep(app, "jobs")
    }

    @MainActor func testAStockCanBeAddedToThePortfolioWithItsSector() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Watchlists"].tap()
        let list = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Favorites,")).firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        list.tap()
        let stock = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "MSFT,")).firstMatch
        XCTAssertTrue(stock.waitForExistence(timeout: 5))
        stock.tap()
        XCTAssertTrue(app.buttons["Add to portfolio"].waitForExistence(timeout: 5))
        app.buttons["Add to portfolio"].tap()
        XCTAssertTrue(app.staticTexts["Banks"].waitForExistence(timeout: 5), "the sector is filled in")
        keep(app, "add-to-portfolio")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["AI analysis"].waitForExistence(timeout: 3) || app.buttons["Add to portfolio"].exists)
        app.buttons["AI analysis"].tap()
        XCTAssertTrue(app.staticTexts["Peers"].waitForExistence(timeout: 5) || app.buttons["Listen"].exists)
        keep(app, "analysis")
    }
}
