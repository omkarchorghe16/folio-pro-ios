import XCTest

/// Taps through the Research tab to Sectors with demo data (no backend) and checks the list and the star.
final class SectorsFlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// A sector row (its name is the label of the row's button, so the star's "Add … to favorites" does not match).
    @MainActor private func sector(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
    }

    /// A watchlist row on the first page of the Watchlists tab.
    @MainActor private func listRow(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(name),")).firstMatch
    }

    /// The heading of a popup card: the app's popups are not system sheets, so they have no navigation bar.
    @MainActor private func popupTitle(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.staticTexts[title]
    }

    @MainActor func testSectorsListShowsFavoritesFirstAndStarToggles() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()

        app.tabBars.buttons["Research"].tap()
        app.buttons["Sectors"].tap()

        // Demo favorites are ids 1 and 3, saved order [3, 1, 2, 4]: so Artificial Intelligence, Aerospace, Agriculture, Banks.
        let ai = sector(app, "Artificial Intelligence")
        XCTAssertTrue(ai.waitForExistence(timeout: 5))
        let names = ["Artificial Intelligence", "Aerospace & Defence", "Agriculture & Fertilizers", "Banks"]
        let ys = names.map { sector(app, $0).frame.minY }
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Gemini")).firstMatch.exists, "names only")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "No saved analysis")).firstMatch.exists)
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
        let row = app.staticTexts["Environment"].firstMatch
        for _ in 0..<4 where !row.exists || !row.isHittable { app.swipeUp() }
        row.tap()
        XCTAssertTrue(app.navigationBars["Environment"].waitForExistence(timeout: 3))
        attach(app, "environment")
    }

    @MainActor func testWatchlistsShowTheFavoriteListFirst() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Watchlists"].tap()
        // First the names of the lists, favorites first; no stocks yet.
        XCTAssertTrue(listRow(app, "Favorites").waitForExistence(timeout: 5))
        XCTAssertTrue(listRow(app, "Core").exists)
        XCTAssertLessThan(listRow(app, "Favorites").frame.minY, listRow(app, "Core").frame.minY)
        XCTAssertFalse(app.staticTexts["MSFT"].exists, "stocks are inside the list")
        attach(app, "watchlists")
        listRow(app, "Favorites").tap()
        XCTAssertTrue(app.staticTexts["MSFT"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["$100.00"].waitForExistence(timeout: 5), "demo price of the first stock")
        XCTAssertFalse(app.staticTexts["AAPL"].exists, "the Favorites list holds only MSFT")
        app.navigationBars.buttons.firstMatch.tap()
        listRow(app, "Core").tap()
        XCTAssertTrue(app.staticTexts["AAPL"].waitForExistence(timeout: 3))
        attach(app, "watchlist-stocks")
        // The demo account chose the 52-week range: a bar under each price, and a column of the table.
        let range = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "52-week range: low 80.00")).firstMatch
        XCTAssertTrue(range.waitForExistence(timeout: 5))
        app.buttons["Show as a table"].tap()
        XCTAssertTrue(app.buttons["Sort by 52-week range"].waitForExistence(timeout: 3))
        app.swipeLeft()
        XCTAssertTrue(range.exists)
        attach(app, "watchlist-table")
    }

    @MainActor func testReorderPopupOpensInTheMiddleAndEditModeShowsHandles() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Watchlists"].tap()
        XCTAssertTrue(listRow(app, "Favorites").waitForExistence(timeout: 5))
        app.buttons["Reorder"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 3), "reorder mode shows Done")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Reorder Core")).firstMatch
            .waitForExistence(timeout: 3), "a drag handle on each list")
        attach(app, "reorder-lists")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Reorder"].waitForExistence(timeout: 3))

        app.tabBars.buttons["Research"].tap()
        app.buttons["Sectors"].tap()
        XCTAssertTrue(sector(app, "Banks").waitForExistence(timeout: 5))
        app.buttons["Reorder"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 3))
        attach(app, "sectors-edit-mode")
    }

    @MainActor func testPortfolioShowsTotalsAllocationAndHoldings() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        // The Portfolio tab is the first one and opens on the overview of both markets.
        XCTAssertTrue(app.staticTexts["$4,000.00"].waitForExistence(timeout: 5), "US total: holdings value plus gold")
        XCTAssertTrue(app.staticTexts["₹4,000.00"].exists, "India total value in rupees")
        attach(app, "overview")
        app.buttons["US"].tap()
        func label(_ text: String) -> XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", text)).firstMatch
        }
        XCTAssertTrue(label("Growth of entries").waitForExistence(timeout: 5))
        // Lists build rows lazily, so scroll to what is below the fold.
        for _ in 0..<3 where !label("Allocation").exists { app.swipeUp() }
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

    @MainActor func testPortfolioHidesAmountsAndOpensTheEditors() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        let total = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "$")).firstMatch
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        app.buttons["Hide amounts"].tap()
        XCTAssertFalse(total.exists, "no dollar amount while hidden")
        attach(app, "overview-hidden")
        app.buttons["Show amounts"].tap()

        app.buttons["US"].tap()
        app.buttons["Update portfolio"].tap()
        XCTAssertTrue(popupTitle(app, "Update US").waitForExistence(timeout: 3))
        XCTAssertTrue(app.textFields["Value now, Gold"].waitForExistence(timeout: 3))
        attach(app, "update-portfolio")
        app.buttons["Cancel"].tap()

        for _ in 0..<5 where !app.buttons["Add holding"].isHittable { app.swipeUp() }
        app.buttons["Add holding"].tap()
        app.textFields["Ticker or company"].tap()
        app.textFields["Ticker or company"].typeText("ccc")
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Gamma Ltd")).firstMatch.tap()
        app.textFields["Average buy price"].tap()
        app.textFields["Average buy price"].typeText("12")
        attach(app, "add-holding")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Save"].waitForNonExistence(timeout: 5), "saving closes the popup")
    }

    @MainActor func testSearchOpensTheStockPage() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Search"].tap()
        let field = app.searchFields["Ticker or company"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("ccc")
        let match = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Gamma Ltd")).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 5))
        attach(app, "search")
        match.tap()
        XCTAssertTrue(app.navigationBars["CCC"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "$100.00")).firstMatch
            .waitForExistence(timeout: 5), "demo price")
        attach(app, "stock")
        XCTAssertLessThan(app.buttons["Add to portfolio"].frame.height, 80, "the buttons keep the height of their text")
        // A link is a button to iOS 18 and a link to iOS 27.
        let finviz = app.descendants(matching: .any)["Finviz"].firstMatch
        for _ in 0..<6 where !finviz.exists { app.swipeUp() }
        XCTAssertTrue(finviz.exists, "research links")
        attach(app, "stock-links")
    }

    @MainActor func testWatchlistAddStarRemoveAndOpenStock() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Watchlists"].tap()
        XCTAssertTrue(listRow(app, "Favorites").waitForExistence(timeout: 5))
        listRow(app, "Favorites").tap()
        XCTAssertTrue(app.staticTexts["MSFT"].waitForExistence(timeout: 5))

        app.buttons["Add stock"].tap()
        app.textFields["Ticker or company"].tap()
        app.textFields["Ticker or company"].typeText("ccc")
        let match = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Gamma Ltd")).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 5))
        match.tap()
        XCTAssertTrue(app.staticTexts["CCC added to Favorites."].waitForExistence(timeout: 5))
        attach(app, "add-stock")
        app.buttons["Done"].tap()

        app.cells.containing(.staticText, identifier: "MSFT").firstMatch.swipeLeft()
        XCTAssertTrue(app.buttons["Remove"].waitForExistence(timeout: 3))
        attach(app, "swipe")
        app.buttons["Unstar"].tap()
        app.staticTexts["MSFT"].tap()
        XCTAssertTrue(app.navigationBars["MSFT"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add to watchlist"].waitForExistence(timeout: 5))
        attach(app, "stock-from-list")
    }

    @MainActor func testSectorAnalysisCanBeReadAndHeardAndOpensAStock() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Research"].tap()
        app.buttons["Sectors"].tap()
        let sector = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Semiconductors")).firstMatch
        let first = sector.waitForExistence(timeout: 5) ? sector : app.cells.firstMatch.buttons.firstMatch
        first.tap()
        XCTAssertTrue(app.staticTexts["A made-up analysis for demos."].waitForExistence(timeout: 5))
        app.buttons["Listen"].tap()
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 5))
        attach(app, "analysis")
        app.buttons["Stop"].tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Gamma Ltd")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["CCC"].waitForExistence(timeout: 5))
    }

    @MainActor func testPlusBesideATickerAsksWhichWatchlistAndSaves() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Research"].tap()
        app.buttons["Sectors"].tap()
        let sector = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Semiconductors")).firstMatch
        let first = sector.waitForExistence(timeout: 5) ? sector : app.cells.firstMatch.buttons.firstMatch
        first.tap()
        XCTAssertTrue(app.staticTexts["A made-up analysis for demos."].waitForExistence(timeout: 5))
        app.buttons["Add CCC to a watchlist"].tap()
        XCTAssertTrue(popupTitle(app, "Add CCC").waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Core, not ticked"].waitForExistence(timeout: 3))
        attach(app, "save-to-watchlist-popup")
        app.buttons["Core, not ticked"].tap()
        XCTAssertTrue(app.buttons["Core, ticked"].waitForExistence(timeout: 3))
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["CCC added to Core."].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Core, already holds CCC"].waitForExistence(timeout: 3))
        attach(app, "save-to-watchlist-saved")
        app.buttons["Close"].tap()
        XCTAssertFalse(popupTitle(app, "Add CCC").waitForExistence(timeout: 2))
    }

    @MainActor func testEtfTypesOpenWithPricesAndAnalysis() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Research"].tap()
        app.buttons["ETFs"].tap()
        XCTAssertTrue(app.staticTexts["Broad market"].waitForExistence(timeout: 5))
        app.buttons["Add Gold to favorites"].tap()
        XCTAssertTrue(app.buttons["Remove Gold from favorites"].waitForExistence(timeout: 3))
        attach(app, "etfs")
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Broad market, 2 ETFs")).firstMatch.tap()
        let etf = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "DDD")).firstMatch
        XCTAssertTrue(etf.waitForExistence(timeout: 5))
        attach(app, "etf-type")
        etf.tap()
        XCTAssertTrue(app.buttons["Price and figures"].waitForExistence(timeout: 5))
        attach(app, "etf-analysis")
    }

    @MainActor func testCryptoGroupOpensACoinsAnalysis() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Research"].tap()
        app.buttons["Crypto"].tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Layer 1, 2 coins")).firstMatch.tap()
        let coin = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Alpha Coin")).firstMatch
        XCTAssertTrue(coin.waitForExistence(timeout: 5))
        attach(app, "crypto-group")
        coin.tap()
        XCTAssertTrue(app.navigationBars["Alpha Coin"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["A made-up analysis for demos."].waitForExistence(timeout: 5))
    }

    @MainActor func testMutualFundCategoryOpensAFund() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Research"].tap()
        app.buttons["Mutual Funds"].tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Flexi Cap, 2 funds")).firstMatch.tap()
        let fund = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Demo Flexi Cap Fund, 1Y")).firstMatch
        XCTAssertTrue(fund.waitForExistence(timeout: 5))
        attach(app, "funds-category")
        fund.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "1,200 Cr")).firstMatch
            .waitForExistence(timeout: 5))
        attach(app, "fund")
    }

    @MainActor func testIpoOpensItsDetails() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Research"].tap()
        app.buttons["IPO"].tap()
        let ipo = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Demo Robotics, ")).firstMatch
        XCTAssertTrue(ipo.waitForExistence(timeout: 5))
        attach(app, "ipos")
        ipo.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "$14.00")).firstMatch
            .waitForExistence(timeout: 5))
        attach(app, "ipo")
    }

    @MainActor func testScreenerShowsTheSavedScreenAndFindsStocks() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Research"].tap()
        app.buttons["Stock screener"].tap()
        let alpha = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Alpha Corp")).firstMatch
        XCTAssertTrue(alpha.waitForExistence(timeout: 5), "the saved screen shows first, with the filters folded away")
        XCTAssertTrue(app.buttons["Add AAA to a watchlist"].exists)
        attach(app, "screener")
        app.buttons["Find stocks"].tap()
        XCTAssertTrue(app.staticTexts["Made-up companies for demos."].waitForExistence(timeout: 5))
        app.buttons["Add AAA to a watchlist"].tap()
        XCTAssertTrue(popupTitle(app, "Add AAA").waitForExistence(timeout: 3))
        attach(app, "screener-save")
    }

    @MainActor func testAdminAsksBeforeAJobAndOpensAPrompt() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["More"].tap()
        app.buttons["Admin"].tap()
        let run = app.buttons["Run Daily news digest"]
        for _ in 0..<4 where !run.exists || !run.isHittable { app.swipeUp() }
        run.tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 5), "asks first")
        attach(app, "admin-confirm")
        // The row's button behind the popup has the same label; only the popup's can be tapped.
        app.buttons.matching(identifier: "Run Daily news digest").allElementsBoundByIndex.last { $0.isHittable }?.tap()
        XCTAssertTrue(app.staticTexts["Demo data: nothing was run."].waitForExistence(timeout: 5))
        attach(app, "admin")
        let prompt = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Stock analysis")).firstMatch
        for _ in 0..<8 where !prompt.isHittable { app.swipeUp() }
        prompt.tap()
        XCTAssertTrue(app.textViews["Prompt"].waitForExistence(timeout: 5))
        attach(app, "admin-prompt")
        app.buttons["Close"].tap()
    }

    @MainActor private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
