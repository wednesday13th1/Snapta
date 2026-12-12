import XCTest

final class StabilityTests: XCTestCase {
    private func launch() -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: "com.snapta.uiqa")
        app.launchEnvironment = ["SNAPTA_COPY_REVIEW":"1"]
        app.launchArguments = ["-snapta.karuta.isMuted", "YES"]
        app.launch(); return app
    }
    private func open(_ name: String, in app: XCUIApplication) {
        let button = app.buttons["review.route." + name]
        for _ in 0..<8 { if button.isHittable { break }; app.swipeUp() }
        XCTAssertTrue(button.isHittable); button.tap()
        XCTAssertTrue(app.buttons["review.close"].waitForExistence(timeout: 5))
    }
    func testSaveFailureKeepsDraft() {
        continueAfterFailure = false
        let app = launch(); open("save-failure", in: app)
        let save = app.buttons["create.save"]
        if !save.isHittable { app.swipeUp() }
        save.tap()
        let error = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "保存できませんでした")).firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(save.isEnabled)
        app.buttons["戻る"].tap()
        XCTAssertEqual(app.textFields["意味を入力"].value as? String, "一つの点から同じ距離にある点をつないだ、丸い形。")
    }
    func testCompactLayouts() {
        continueAfterFailure = false
        let app = launch()
        for name in ["discover", "collection", "folder", "create-word", "create-meaning", "ai-theme", "speech", "game", "result"] {
            open(name, in: app)
            XCTAssertEqual(app.state, .runningForeground)
            let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = "Layout-" + name; attachment.lifetime = .keepAlways; add(attachment)
            app.buttons["review.close"].tap()
        }
    }
}
