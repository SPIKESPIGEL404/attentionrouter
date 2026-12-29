import XCTest

final class OpenNagUITests: XCTestCase {
    @MainActor
    func testReplayAndConsent() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let play = app.buttons["Play sample"]
        XCTAssertTrue(play.waitForExistence(timeout: 8))
        play.tap()
        XCTAssertTrue(app.staticTexts["reminder"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Send reply"].isEnabled)
        let field = app.textFields["Reply or correct me"]
        field.tap()
        field.typeText("I am researching the app")
        app.buttons["Send reply"].tap()
        XCTAssertTrue(app.staticTexts["status"].waitForExistence(timeout: 4))
        XCTAssertEqual(app.staticTexts["status"].label, "On track · no reminder")
        app.buttons["Stop"].tap()
        XCTAssertTrue(play.waitForExistence(timeout: 3))
        play.tap()
        app.buttons["Dismiss"].tap()
        XCTAssertEqual(app.staticTexts["status"].label, "Dismissed")
        app.buttons["Pause"].tap()
        XCTAssertFalse(app.staticTexts["reminder"].exists)
        app.buttons["My screenshots"].tap()
        XCTAssertFalse(app.buttons["Review screenshots"].isEnabled)
        app.buttons["Edit"].tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 3))
        app.buttons["Cancel"].tap()
        XCTAssertFalse(app.buttons["Review screenshots"].isEnabled)
    }
}
