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

    @MainActor func testControlsCanBeTappedAndAreDescribed() throws {
        let app = launch()
        try visitMainScreens(app) { _ in
            try app.performAccessibilityAudit(for: [.hitRegion, .sufficientElementDescription, .trait])
        }
    }

    @MainActor func testLargeTextScreens() {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        visitMainScreens(app) { screen in
            // The button comes with the loaded list: wait for it, so the picture is not taken too early.
            if screen == "ETFs" { XCTAssertTrue(app.buttons["Reorder"].waitForExistence(timeout: 5)) }
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "large-\(screen)"
            shot.lifetime = .keepAlways
            add(shot)
        }
    }
}
