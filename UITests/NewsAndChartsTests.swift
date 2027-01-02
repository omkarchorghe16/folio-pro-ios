import XCTest

/// News, charts and sharing of an analysis, and the saved filters of the screener, with demo data.
final class NewsAndChartsTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor private func openResearch(_ page: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Research"].tap()
        app.buttons[page].tap()
        return app
    }

    @MainActor private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor func testNewsOpensTheStockAndItsAnalysisHasChartsAndAPDF() {
        let app = openResearch("News")
        XCTAssertTrue(app.staticTexts["Today"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Yesterday"].exists)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Another example headline for MSFT")).firstMatch.tap()
        let analysis = app.buttons["AI analysis"]
        XCTAssertTrue(analysis.waitForExistence(timeout: 5))
        analysis.tap()
        let charts = app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH %@", "Chart"))
        XCTAssertTrue(charts.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(charts.firstMatch.value as? String, "Attractiveness High, Risk level Medium, Valuation Fair, Opportunity High")
        app.buttons["Share this analysis"].tap()
        XCTAssertTrue(app.buttons["Text"].waitForExistence(timeout: 3))
        app.buttons["PDF with charts"].tap()
        let sheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1.5)
        attach(app, "share-pdf")
    }

    @MainActor func testASectorShowsItsMarketAsColumns() {
        let app = openResearch("Sectors")
        app.buttons["All"].tap()
        let sector = app.buttons["Artificial Intelligence"]
        XCTAssertTrue(sector.waitForExistence(timeout: 5))
        sector.tap()
        let market = app.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS %@", "2027 (forecast) 112 USD bn")).firstMatch
        for _ in 0..<4 where !market.exists || !market.isHittable { app.swipeUp() }
        XCTAssertTrue(market.isHittable)
        attach(app, "sector-charts")
    }

    /// Two stocks are chosen, their figures compared, and their analyses read topic by topic under the pinned names.
    @MainActor func testTwoStocksAreChosenAndCompared() {
        let app = openResearch("Compare")
        for (slot, ticker) in [("Add the first stock", "ccc"), ("Add the second stock", "bbb")] {
            XCTAssertTrue(app.buttons[slot].waitForExistence(timeout: 5))
            app.buttons[slot].tap()
            let field = app.textFields["Ticker or company"]
            XCTAssertTrue(field.waitForExistence(timeout: 3))
            field.tap()
            field.typeText(ticker)
            if ticker == "ccc" { attach(app, "compare-picker") }
            let match = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", ticker.uppercased() + ",")).firstMatch
            XCTAssertTrue(match.waitForExistence(timeout: 5))
            match.tap()
        }
        let ratio = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "P/E")).firstMatch
        XCTAssertTrue(ratio.waitForExistence(timeout: 5))
        XCTAssertEqual(ratio.value as? String, "CCC 21.5, BBB 11")
        attach(app, "compare-figures")
        app.buttons["AI analysis"].tap()
        XCTAssertTrue(app.buttons["Fetch AI for BBB"].waitForExistence(timeout: 5))
        app.buttons["Fetch AI for BBB"].tap()
        XCTAssertTrue(app.staticTexts["Analysed today. You can fetch a new one tomorrow."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Fetch AI for BBB"].isEnabled)
        attach(app, "compare-analysis")
        app.buttons["Topics"].tap()
        app.buttons["Risks"].tap()
        XCTAssertTrue(app.staticTexts["Demo risk"].firstMatch.waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "CCC, Gamma")).firstMatch.isHittable, "the names stay at the top")
        let names = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "CCC, Gamma")).firstMatch.frame
        XCTAssertGreaterThan(app.staticTexts["Risks"].firstMatch.frame.minY, names.maxY, "the names do not cover the heading")
        attach(app, "compare-topic")
    }

    @MainActor func testScreenerFiltersAreSavedUnderANameAndChosenAgain() {
        let app = openResearch("Stock screener")
        let filters = app.buttons["Filters: any listed company"]
        XCTAssertTrue(filters.waitForExistence(timeout: 5))
        filters.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "P/E ratio")).firstMatch.tap()
        app.buttons["Under 15"].tap()
        app.buttons["Saved filters"].tap()
        app.buttons["Save these filters…"].tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 3))
        name.typeText("Cheap")
        attach(app, "screener-name")
        app.buttons["Save"].tap()
        app.swipeUp()
        app.buttons["Clear filters"].tap()
        XCTAssertTrue(app.buttons["Saved filters"].waitForExistence(timeout: 3))
        app.buttons["Saved filters"].tap()
        let saved = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Cheap")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 3))
        attach(app, "screener-saved")
        saved.tap()
        for _ in 0..<3 where !app.buttons["Filters: 1 chosen"].isHittable { app.swipeDown() }
        XCTAssertTrue(app.buttons["Filters: 1 chosen"].waitForExistence(timeout: 5))
    }
}
