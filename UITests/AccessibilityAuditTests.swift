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

    @MainActor private func visitMainScreens(_ app: XCUIApplication, _ visit: (String) throws -> Void) rethrows {
        for tab in ["Portfolio", "Watchlists", "Research", "Search", "More"] {
            app.tabBars.buttons[tab].tap()
            try visit(tab)
        }
        app.buttons["Admin"].tap()
        try visit("Admin")
        app.tabBars.buttons["Research"].tap()
        for screen in ["Sectors", "Stock screener", "IPO", "ETFs", "Crypto", "Mutual Funds"] {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", screen)).firstMatch.tap()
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
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "large-\(screen)"
            shot.lifetime = .keepAlways
            add(shot)
        }
    }
}
