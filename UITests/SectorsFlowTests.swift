import XCTest

/// Taps through the Research tab to Sectors with demo data (no backend) and checks the list and the star.
final class SectorsFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testSectorsListShowsFavoritesFirstAndStarToggles() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()

        app.tabBars.buttons["Research"].tap()
        app.buttons["Sectors"].tap()

        // Demo favorites are ids 1 and 3, saved order [3, 1, 2, 4]: so Artificial Intelligence, Aerospace, Agriculture, Banks.
        let ai = app.staticTexts["Artificial Intelligence"]
        XCTAssertTrue(ai.waitForExistence(timeout: 5))
        let names = ["Artificial Intelligence", "Aerospace & Defence", "Agriculture & Fertilizers", "Banks"]
        let ys = names.map { app.staticTexts[$0].frame.minY }
        XCTAssertEqual(ys, ys.sorted(), "sectors are not in the expected order")
        attach(app, "sectors")

        let star = app.buttons["Add Banks to favorites"]
        XCTAssertTrue(star.exists)
        star.tap()
        XCTAssertTrue(app.buttons["Remove Banks from favorites"].waitForExistence(timeout: 3))
        attach(app, "sectors-starred")
    }

    @MainActor func testEnvironmentScreenAndMoreTab() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["More"].tap()
        XCTAssertTrue(app.buttons["Admin"].exists)
        attach(app, "more")
        app.staticTexts["Environment"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Environment"].waitForExistence(timeout: 3))
        attach(app, "environment")
    }

    @MainActor func testWatchlistsShowTheFavoriteListFirst() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Watchlists"].tap()
        XCTAssertTrue(app.staticTexts["MSFT"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["$100.00"].waitForExistence(timeout: 5), "demo price of the first stock")
        XCTAssertFalse(app.staticTexts["AAPL"].exists, "the Favorites list holds only MSFT")
        app.buttons["Choose watchlist"].tap()
        app.buttons["Core"].tap()
        XCTAssertTrue(app.staticTexts["AAPL"].waitForExistence(timeout: 3))
        attach(app, "watchlists")
    }

    @MainActor func testPortfolioShowsTotalsAllocationAndHoldings() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        // The Portfolio tab is the first one and opens on the overview of both markets.
        XCTAssertTrue(app.staticTexts["$12,500.00"].waitForExistence(timeout: 5), "US total value")
        XCTAssertTrue(app.staticTexts["₹12,500.00"].exists, "India total value in rupees")
        attach(app, "overview")
        app.buttons["US"].tap()
        func label(_ text: String) -> XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", text)).firstMatch
        }
        XCTAssertTrue(label("Growth").waitForExistence(timeout: 5))
        XCTAssertTrue(label("Allocation").exists)
        attach(app, "portfolio")
        // Lists build rows lazily, so scroll to the holdings and the sector section.
        for _ in 0..<4 where !app.staticTexts["BBB"].exists { app.swipeUp() }
        XCTAssertTrue(app.staticTexts["AAA"].exists)
        XCTAssertTrue(app.staticTexts["BBB"].exists)
        XCTAssertTrue(label("Sector allocation").exists || label("Stock holdings").exists)
        attach(app, "portfolio-holdings")
        app.buttons["India"].tap()
        let rupees = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "₹")).firstMatch
        XCTAssertTrue(rupees.waitForExistence(timeout: 5), "India shows rupees")
    }

    @MainActor private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
