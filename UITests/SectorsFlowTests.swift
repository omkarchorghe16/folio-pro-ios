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

    /// Opens a research page and its whole list: the page itself opens on its overview.
    @MainActor private func openAll(_ app: XCUIApplication, _ page: String) {
        app.buttons[page].tap()
        XCTAssertTrue(app.buttons["All"].waitForExistence(timeout: 5))
        app.buttons["All"].tap()
    }

    /// A watchlist row on the first page of the Watchlists tab.
    @MainActor private func listRow(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(name),")).firstMatch
    }

    /// A stock's row: its button starts with the symbol.
    @MainActor private func stockRow(_ app: XCUIApplication, _ symbol: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(symbol),")).firstMatch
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
        openAll(app, "Sectors")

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
        XCTAssertFalse(stockRow(app, "MSFT").exists, "stocks are inside the list")
        attach(app, "watchlists")
        listRow(app, "Favorites").tap()
        let priced = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'MSFT,' AND label CONTAINS '$100.00'")).firstMatch
        XCTAssertTrue(priced.waitForExistence(timeout: 5), "demo price of the first stock")
        XCTAssertFalse(stockRow(app, "AAPL").exists, "the Favorites list holds only MSFT")
        app.navigationBars.buttons.firstMatch.tap()
        listRow(app, "Core").tap()
        XCTAssertTrue(stockRow(app, "AAPL").waitForExistence(timeout: 3))
        attach(app, "watchlist-stocks")
        // The demo account chose the 52-week range: a small bar in each row, and a column of the table.
        let range = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "52-week range: low 80.00")).firstMatch
        XCTAssertTrue(range.waitForExistence(timeout: 5))
        // A tap on a badge shows the next figure in every row.
        app.buttons["Day change %, +1.20%"].tap()
        XCTAssertTrue(app.buttons["Day change, +1.25"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Day change, -0.80"].exists, "the other rows follow")
        app.buttons["Day change, +1.25"].tap()
        app.buttons["List options"].tap()
        app.buttons["Show as a table"].tap()
        XCTAssertTrue(app.buttons["Sort by 52-week range"].waitForExistence(timeout: 3))
        app.swipeLeft()
        XCTAssertTrue(range.exists)
        attach(app, "watchlist-table")
    }

    /// A list of stocks shows at least nine rows between the bars, without scrolling.
    @MainActor func testAWatchlistShowsAtLeastNineStocksAtOnce() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Watchlists"].tap()
        XCTAssertTrue(listRow(app, "Long list").waitForExistence(timeout: 5))
        listRow(app, "Long list").tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'DEMO1,' AND label CONTAINS '$'")).firstMatch
            .waitForExistence(timeout: 5))
        attach(app, "watchlist-long")
        let top = app.navigationBars.firstMatch.frame.maxY, bottom = app.tabBars.firstMatch.frame.minY
        let rows = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'DEMO'")).allElementsBoundByIndex.map(\.frame)
        let whole = rows.filter { $0.minY >= top && $0.maxY <= bottom }.count
        XCTAssertGreaterThanOrEqual(whole, 9, "only \(whole) stocks fit on the screen")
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
        openAll(app, "Sectors")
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
        func total(_ text: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        }
        XCTAssertTrue(total("$5,108.00").waitForExistence(timeout: 5), "US total: holdings value plus gold")
        XCTAssertTrue(total("₹5,108.00").exists, "India total value in rupees")
        // The day's movers of both markets, each in its own currency.
        XCTAssertTrue(total("$1,000.00").waitForExistence(timeout: 5) && total("₹1,000.00").exists)
        attach(app, "overview")
        app.buttons["US"].tap()
        func label(_ text: String) -> XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", text)).firstMatch
        }
        // The holdings come first; allocation and growth are one tap away, without scrolling.
        XCTAssertTrue(stockRow(app, "AAA").waitForExistence(timeout: 5))
        XCTAssertTrue(stockRow(app, "BBB").exists && stockRow(app, "BBB").isHittable)
        attach(app, "portfolio-holdings")
        app.buttons["Allocation"].tap()
        XCTAssertTrue(label("By type").waitForExistence(timeout: 3) && label("By sector").exists)
        attach(app, "portfolio-allocation")
        app.buttons["Holdings"].tap()
        stockRow(app, "AAA").tap()
        XCTAssertTrue(app.navigationBars["AAA"].waitForExistence(timeout: 5), "a holding opens its stock page")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["India"].tap()
        let rupees = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "₹")).firstMatch
        XCTAssertTrue(rupees.waitForExistence(timeout: 5), "India shows rupees")
    }

    /// The web's Sectors & company size, Rebalance and Performance & risk tabs.
    @MainActor func testPortfolioShowsSizesRebalanceAndPerformance() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        func text(_ part: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
        }
        XCTAssertTrue(app.buttons["US"].waitForExistence(timeout: 5))
        app.buttons["US"].tap()
        app.buttons["Allocation"].tap()
        for _ in 0..<4 where !text("Size not set").isHittable { app.swipeUp() }
        XCTAssertTrue(text("Size not set").exists, "the demo fund's types do not tell its size")
        attach(app, "portfolio-sizes")
        for _ in 0..<4 where !app.buttons["Rebalance"].isHittable { app.swipeDown() }

        app.buttons["Rebalance"].tap()
        XCTAssertTrue(text("Mid cap, 47.4%, No target").waitForExistence(timeout: 5))
        app.buttons["Targets and limits"].tap()
        let target = app.textFields["Mid cap %"]
        XCTAssertTrue(target.waitForExistence(timeout: 3))
        target.tap()
        target.typeText("60")
        attach(app, "portfolio-plan")
        app.buttons["Save"].tap()
        XCTAssertTrue(text("Mid cap, 47.4% of 60.0%, Add $264.80").waitForExistence(timeout: 3))
        attach(app, "portfolio-rebalance")
        app.swipeUp()
        attach(app, "portfolio-themes")
        for _ in 0..<4 where !app.buttons["Returns"].isHittable { app.swipeDown() }

        app.buttons["Returns"].tap()
        XCTAssertTrue(text("AAA, 47.4% of the value").waitForExistence(timeout: 5))
        attach(app, "portfolio-performance")
        for _ in 0..<4 where !text("Growth of entries").isHittable { app.swipeUp() }
        XCTAssertTrue(text("Beta 1.2").exists && text("Growth of entries").exists)
        attach(app, "portfolio-risk")
    }

    @MainActor func testPortfolioHidesAmountsAndOpensTheEditors() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        // The value and gain; the market price of a stock is not private, so it stays.
        let total = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS '$5,108.00' OR label CONTAINS '+208.00' OR label CONTAINS '$1,000.00'")).firstMatch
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
        let finviz = app.descendants(matching: .any)["Open CCC on Finviz"].firstMatch
        XCTAssertTrue(finviz.isHittable, "the research sites are icons under the buttons")
    }

    @MainActor func testWatchlistAddStarRemoveAndOpenStock() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Watchlists"].tap()
        XCTAssertTrue(listRow(app, "Favorites").waitForExistence(timeout: 5))
        listRow(app, "Favorites").tap()
        XCTAssertTrue(stockRow(app, "MSFT").waitForExistence(timeout: 5))

        app.buttons["Add stock"].tap()
        app.textFields["Ticker or company"].tap()
        app.textFields["Ticker or company"].typeText("ccc")
        let match = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Gamma Ltd")).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 5))
        match.tap()
        XCTAssertTrue(app.staticTexts["CCC added to Favorites."].waitForExistence(timeout: 5))
        attach(app, "add-stock")
        app.buttons["Done"].tap()

        stockRow(app, "MSFT").swipeLeft()
        XCTAssertTrue(app.buttons["Remove"].waitForExistence(timeout: 3))
        attach(app, "swipe")
        stockRow(app, "MSFT").swipeRight()
        app.buttons["Remove MSFT from favorites"].tap()
        XCTAssertTrue(app.buttons["Add MSFT to favorites"].waitForExistence(timeout: 3), "the star is on the row itself")
        stockRow(app, "MSFT").tap()
        XCTAssertTrue(app.navigationBars["MSFT"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add to watchlist"].waitForExistence(timeout: 5))
        attach(app, "stock-from-list")
    }

    @MainActor func testSectorAnalysisCanBeReadAndHeardAndOpensAStock() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Research"].tap()
        openAll(app, "Sectors")
        let first = sector(app, "Artificial Intelligence")
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.tap()
        XCTAssertTrue(app.staticTexts["A made-up analysis for demos."].waitForExistence(timeout: 5))
        app.buttons["Listen"].tap()
        XCTAssertTrue(app.buttons["Stop"].waitForExistence(timeout: 5))
        attach(app, "analysis")
        app.buttons["Stop"].tap()
        app.buttons["Fetch AI"].tap()
        XCTAssertTrue(app.staticTexts["Analysed today. You can fetch a new one tomorrow."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Fetch AI"].isEnabled)
        attach(app, "analysis-of-today")
        let gamma = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Gamma Ltd")).firstMatch
        for _ in 0..<6 where !gamma.exists || !gamma.isHittable { app.swipeUp() }
        gamma.tap()
        XCTAssertTrue(app.navigationBars["CCC"].waitForExistence(timeout: 5))
    }

    /// With large text the demo analysis is longer than the screen, so its last line is reached only by following the voice.
    @MainActor func testListenScrollsToTheLineBeingRead() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL",
                               "-folio.readingSpeed", "1.3"]
        app.launch()
        app.tabBars.buttons["Research"].tap()
        openAll(app, "Sectors")
        let first = sector(app, "Artificial Intelligence")
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.tap()
        XCTAssertTrue(app.staticTexts["A made-up analysis for demos."].waitForExistence(timeout: 5))
        let last = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Made-up text that explains the risk")).firstMatch
        XCTAssertFalse(last.exists && last.isHittable, "the last line must start below the screen")
        app.buttons["Listen"].tap()
        let isShown = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in last.exists && last.isHittable }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [isShown], timeout: 60), .completed)
        attach(app, "listen-follows")
    }

    @MainActor func testPlusBesideATickerAsksWhichWatchlistAndSaves() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Research"].tap()
        openAll(app, "Sectors")
        let first = sector(app, "Artificial Intelligence")
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.tap()
        XCTAssertTrue(app.staticTexts["A made-up analysis for demos."].waitForExistence(timeout: 5))
        let plus = app.buttons["Add CCC to a watchlist"]
        for _ in 0..<6 where !plus.exists || !plus.isHittable { app.swipeUp() }
        plus.tap()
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
        openAll(app, "ETFs")
        XCTAssertTrue(app.staticTexts["Broad market"].waitForExistence(timeout: 5))
        app.buttons["Add Gold to favorites"].tap()
        XCTAssertTrue(app.buttons["Remove Gold from favorites"].waitForExistence(timeout: 3))
        attach(app, "etfs")
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Broad market, 2 ETFs")).firstMatch.tap()
        let etf = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "DDD")).firstMatch
        XCTAssertTrue(etf.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["AI analysis of this type"].exists)
        attach(app, "etf-type")
        etf.tap()
        XCTAssertTrue(app.buttons["Price and figures"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["Open DDD on TradingView"].firstMatch.exists)
        attach(app, "etf-analysis")
    }

    @MainActor func testFavoriteEtfsAndCoinsAreOnTopAndOpenTheirAnalysis() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Research"].tap()
        for (page, heading, row) in [("ETFs", "Favorite ETFs", "GGG, Gamma Gold"), ("Crypto", "Favorite coins", "GGG, Gamma Token")] {
            openAll(app, page)
            XCTAssertTrue(app.staticTexts[heading].waitForExistence(timeout: 5))
            attach(app, "favorites-\(page)")
            app.buttons[row].tap()
            XCTAssertTrue(app.staticTexts["A made-up analysis for demos."].waitForExistence(timeout: 5), row)
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(app.staticTexts[heading].waitForExistence(timeout: 5))
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    /// Each page opens on its overview; its latest analyses open, and a subject without an analysis lists what belongs to it.
    @MainActor func testResearchPagesOpenOnTheirOverview() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        app.tabBars.buttons["Research"].tap()
        func row(_ text: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        }
        for (page, heading, analysis) in [("ETFs", "Top risers, 30 Dec 2026", "DDD, "), ("Crypto", "Favorite coins", "AAA · Alpha Coin"),
                                          ("IPO", "Coming next", "Demo Robotics, "), ("Sectors", "Not analysed yet", "Aerospace & Defence › Example industry")] {
            app.buttons[page].tap()
            XCTAssertTrue(app.staticTexts[heading].waitForExistence(timeout: 5), page)
            XCTAssertTrue(app.staticTexts["Latest AI analyses"].exists, page)
            XCTAssertTrue(row(analysis).exists, page)
            XCTAssertFalse(app.buttons["Reorder"].exists, "only the whole list can be put in order")
            attach(app, "overview-\(page)")
            if page != "Sectors" { app.navigationBars.buttons.firstMatch.tap() }
        }
        row("Agriculture & Fertilizers").tap()
        XCTAssertTrue(app.staticTexts["No analysis yet"].waitForExistence(timeout: 5))
        attach(app, "no-analysis")
        row("Second industry").tap()
        XCTAssertTrue(app.navigationBars["Second industry"].waitForExistence(timeout: 5))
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
        XCTAssertTrue(app.descendants(matching: .any)["Open Demo Flexi Cap Fund on Groww"].firstMatch.exists)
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
