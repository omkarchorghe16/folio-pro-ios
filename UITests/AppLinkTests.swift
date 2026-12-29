import XCTest

/// The QR code of the web app's Admin > iPhone app holds `foliopro://open`.
final class AppLinkTests: XCTestCase {
    @MainActor func testTheAppLinkOpensTheApp() {
        let app = XCUIApplication()
        app.launchArguments = ["-FolioDemo"]
        app.launch()
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10) || app.state == .runningBackgroundSuspended)

        XCUIDevice.shared.system.open(URL(string: "foliopro://open")!)
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]
        if ask.waitForExistence(timeout: 3) { ask.tap() }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
    }
}
