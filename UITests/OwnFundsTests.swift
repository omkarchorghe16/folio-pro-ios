import XCTest

/// Mutual funds the person bought and sold: the line in the India portfolio, a sale and its undo, the patterns, and buying from a fund's page.
final class OwnFundsTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"] + extra
        app.launch()
        return app
    }

    @MainActor private func keep(_ app: XCUIApplication, _ name: String) {
        Thread.sleep(forTimeInterval: 0.6)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor private func text(_ app: XCUIApplication, _ part: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    @MainActor private func button(_ app: XCUIApplication, _ start: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    @MainActor private func openFunds(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["India"].waitForExistence(timeout: 5))
        app.buttons["India"].tap()
        XCTAssertTrue(text(app, "2 funds, not in the total above").waitForExistence(timeout: 5))
        keep(app, "funds-line")
        button(app, "Mutual funds").tap()
        XCTAssertTrue(app.navigationBars["Your mutual funds"].waitForExistence(timeout: 5))
    }

    @MainActor func testAFundIsSoldAndTheSaleUndone() throws {
        let app = launch()
        openFunds(app)
        XCTAssertTrue(button(app, "Demo Value Fund").waitForExistence(timeout: 5))
        keep(app, "funds-held")
        app.buttons["Patterns"].tap()
        XCTAssertTrue(text(app, "Too much of the same").waitForExistence(timeout: 3))
        keep(app, "funds-patterns")
        text(app, "Too much of the same").tap()
        XCTAssertTrue(text(app, "2 funds").waitForExistence(timeout: 3))
        keep(app, "funds-pattern-open")
        app.buttons["Funds"].tap()

        button(app, "Demo Value Fund").tap()
        XCTAssertTrue(app.buttons["Sell"].waitForExistence(timeout: 3))
        keep(app, "fund-position")
        try app.performAccessibilityAudit(for: [.hitRegion, .sufficientElementDescription, .trait])
        app.buttons["Sell"].tap()
        XCTAssertTrue(text(app, "These units cost").waitForExistence(timeout: 5), "the NAV of the day fills in the amount")
        keep(app, "fund-sell")
        app.buttons["Save sale"].tap()
        XCTAssertTrue(text(app, "Nothing held any more").waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["Sold"].tap()
        XCTAssertTrue(text(app, "2 sales").waitForExistence(timeout: 3))
        keep(app, "funds-sold")
        button(app, "Demo Value Fund").tap()
        XCTAssertTrue(app.buttons["Undo sale"].waitForExistence(timeout: 3))
        keep(app, "fund-sale")
        app.buttons["Undo sale"].tap()
        XCTAssertTrue(text(app, "count as held again").waitForExistence(timeout: 3))
        // The page behind the popup has a button of the same name, further up.
        app.buttons.matching(identifier: "Undo sale").allElementsBoundByIndex.max { $0.frame.minY < $1.frame.minY }?.tap()
        XCTAssertTrue(text(app, "1 sale").waitForExistence(timeout: 5))
    }

    @MainActor func testTheSplitShowsWhereTheMoneyIs() throws {
        let app = launch()
        openFunds(app)
        app.buttons["Split"].tap()
        XCTAssertTrue(text(app, "Equity: Flexi Cap").waitForExistence(timeout: 5))
        keep(app, "split-top")
        try app.performAccessibilityAudit(for: [.hitRegion, .sufficientElementDescription, .trait])
        let company = text(app, "Held in 3 ways")
        for _ in 0..<4 where !company.isHittable { app.swipeUp() }
        company.tap()
        XCTAssertTrue(text(app, "Your own shares (CCC)").waitForExistence(timeout: 3), "an own stock counts beside the funds")
        app.swipeUp()
        keep(app, "split-companies")
    }

    @MainActor func testASipIsSavedFromTheFundsPage() {
        let app = launch()
        app.tabBars.buttons["Research"].tap()
        app.buttons["Mutual Funds"].tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Flexi Cap, 2 funds")).firstMatch.tap()
        XCTAssertTrue(button(app, "Demo Value Fund").waitForExistence(timeout: 5))
        button(app, "Demo Value Fund").tap()
        XCTAssertTrue(app.buttons["Buy"].waitForExistence(timeout: 5))
        keep(app, "fund-page")
        app.buttons["Buy"].tap()
        XCTAssertTrue(text(app, "Already saved for this fund").waitForExistence(timeout: 5))
        keep(app, "fund-buy")
        app.buttons["SIP, monthly"].tap()
        app.textFields["Monthly amount"].tap()
        app.textFields["Monthly amount"].typeText("2000")
        XCTAssertTrue(text(app, "So far: ₹2,000 invested").waitForExistence(timeout: 5))
        keep(app, "fund-buy-sip")
        app.buttons["Save"].tap()
        XCTAssertTrue(text(app, "Saved under Portfolio").waitForExistence(timeout: 5))
    }

    @MainActor func testLargeTextKeepsTheFundsReadable() {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        openFunds(app)
        keep(app, "large-funds")
        app.buttons["Split"].tap()
        XCTAssertTrue(text(app, "Equity: Flexi Cap").waitForExistence(timeout: 5))
        app.swipeUp()
        keep(app, "large-split")
        app.swipeUp()
        app.swipeUp()
        keep(app, "large-split-companies")
        for _ in 0..<6 where !app.buttons["Funds"].isHittable { app.swipeDown() }
        app.buttons["Funds"].tap()
        for _ in 0..<5 where !button(app, "Demo Value Fund").isHittable { app.swipeUp() }
        button(app, "Demo Value Fund").tap()
        XCTAssertTrue(app.buttons["Sell"].waitForExistence(timeout: 3))
        keep(app, "large-position")
    }
}
