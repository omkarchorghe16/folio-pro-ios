import XCTest

/// Apple's accessibility audit on the main screens, with demo data. It covers the two checks this app can fully
/// meet: controls that are big enough to tap and that have a description. The others also report system bars,
/// segmented controls and search fields, so large text is checked by eye with `testLargeTextScreens`.
final class AccessibilityAuditTests: XCTestCase {
    @MainActor private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"] + extra
        app.launch()
        return app
    }

    /// Waits (at most 10 seconds) until the screen stops changing: controls that still slide in or load are measured too small.
    @MainActor private func waitUntilStill(_ app: XCUIApplication) {
        var last = app.screenshot().pngRepresentation
        for _ in 0..<20 {
            Thread.sleep(forTimeInterval: 0.5)
            let now = app.screenshot().pngRepresentation
            if now == last { return }
            last = now
        }
    }

    @MainActor private func visitMainScreens(_ app: XCUIApplication, _ visit: (String) throws -> Void) rethrows {
        for tab in ["Portfolio", "Watchlists", "Research", "Search", "More"] {
            app.tabBars.buttons[tab].tap()
            waitUntilStill(app)
            try visit(tab)
        }
        app.buttons["Admin"].tap()
        waitUntilStill(app)
        try visit("Admin")
        app.tabBars.buttons["Research"].tap()
        for screen in ["Sectors", "Stock screener", "IPO", "ETFs", "Crypto", "Mutual Funds"] {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", screen)).firstMatch.tap()
            waitUntilStill(app)
            try visit(screen)
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    /// The pages behind the first ones: a stock, its popup and its analysis, the news and a comparison.
    @MainActor private func visitDeeperScreens(_ app: XCUIApplication, _ visit: (String) throws -> Void) rethrows {
        func see(_ name: String) throws { waitUntilStill(app); try visit(name) }
        func button(_ start: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }
        /// Scrolls until the button can be tapped: with large text it can be below the screen.
        func tap(_ start: String) {
            XCTAssertTrue(button(start).waitForExistence(timeout: 5), start)
            for _ in 0..<6 where !button(start).isHittable { app.swipeUp() }
            button(start).tap()
        }
        app.tabBars.buttons["Watchlists"].tap()
        tap("Core,")
        tap("MSFT,")
        try see("Stock")
        tap("Add to portfolio")
        try see("Add holding popup")
        app.buttons["Cancel"].tap()
        tap("AI analysis")
        try see("Analysis")
        app.swipeUp()
        try see("Analysis charts")
        app.tabBars.buttons["Research"].tap()
        tap("News")
        try see("News")
        app.navigationBars.buttons.firstMatch.tap()
        tap("Stock screener")
        tap("Compare two")
        for symbol in ["AAA", "BBB"] { tap("\(symbol), ") }
        try see("Compare popup")
        app.buttons["Compare"].tap()
        try see("Compare")
    }

    @MainActor private func keepPicture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor func testDeeperControlsCanBeTappedAndAreDescribed() throws {
        let app = launch()
        try visitDeeperScreens(app) { screen in
            keepPicture(app, screen)
            try app.performAccessibilityAudit(for: [.hitRegion, .sufficientElementDescription, .trait])
        }
    }

    @MainActor func testLargeTextDeeperScreens() {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        visitDeeperScreens(app) { keepPicture(app, "large-\($0)") }
    }

    @MainActor func testControlsCanBeTappedAndAreDescribed() throws {
        let app = launch()
        try visitMainScreens(app) { _ in
            try app.performAccessibilityAudit(for: [.hitRegion, .sufficientElementDescription, .trait])
        }
    }

    @MainActor func testLargeTextScreens() {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        visitMainScreens(app) { screen in
            // The heading comes with the loaded list: wait for it, so the picture is not taken too early.
            if screen == "ETFs" { XCTAssertTrue(app.staticTexts["Favorite ETFs"].waitForExistence(timeout: 5)) }
            keepPicture(app, "large-\(screen)")
        }
    }
}
