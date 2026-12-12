import XCTest

final class KeyboardTests: XCTestCase {
    private func dismissSystemKeyboardTip(_ app: XCUIApplication) {
        // A fresh simulator can cover the keys with Apple's globe-key onboarding.
        for host in [app, XCUIApplication(bundleIdentifier: "com.apple.springboard")] {
            let button = host.buttons.matching(NSPredicate(format: "label == %@ OR label == %@", "Continue", "続ける")).firstMatch
            if button.waitForExistence(timeout: 1) { button.tap() }
        }
    }
    func testJapaneseKanaInput() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "com.snapta.uiqa")
        app.launchEnvironment = ["SNAPTA_COPY_REVIEW":"1"]; app.launch()
        app.buttons["review.route.create-word"].tap()
        let field = app.textFields["言葉を入力"]; field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        for _ in 0..<6 {
            if app.keys["か"].waitForExistence(timeout: 1) && app.keys["さ"].exists { break }
            let next = app.buttons.matching(NSPredicate(format: "label == %@ OR label == %@", "次のキーボード", "Next keyboard")).firstMatch
            XCTAssertTrue(next.exists); next.tap()
        }
        XCTAssertTrue(app.keys["あ"].waitForExistence(timeout: 5))
        dismissSystemKeyboardTip(app)
        let key = app.keys["あ"]
        print("KANA KEY FRAME " + key.frame.debugDescription)
        let keyboardShot = XCTAttachment(screenshot: app.screenshot()); keyboardShot.name = "Kana before typing"; keyboardShot.lifetime = .keepAlways; add(keyboardShot)
        key.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        print("KANA FIELD BEFORE DISMISS " + String(describing: field.value))
        XCTAssertEqual(field.value as? String, "あ")
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        app.staticTexts["2 / 4"].firstMatch.tap()
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCTAssertEqual(field.value as? String, "あ")
        field.tap(); XCTAssertTrue(app.keys["あ"].waitForExistence(timeout: 5))
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = "Japanese kana keyboard"; attachment.lifetime = .keepAlways; add(attachment)
    }
    func testOutsideTapDismissesWithoutBreakingEditing() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "com.snapta.uiqa")
        app.launchEnvironment = ["SNAPTA_COPY_REVIEW":"1"]
        app.launch()
        app.buttons["review.route.create-word"].tap()
        let field = app.textFields["言葉を入力"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap(); XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        dismissSystemKeyboardTip(app)
        let latinKey = app.keys.matching(NSPredicate(format: "label ==[c] %@", "a")).firstMatch
        if latinKey.exists {
            latinKey.tap(); XCTAssertTrue(app.keyboards.firstMatch.exists)
            field.typeText(XCUIKeyboardKey.delete.rawValue)
        }
        field.typeText("ことば")
        field.tap(); XCTAssertTrue(app.keyboards.firstMatch.exists)
        app.staticTexts["2 / 4"].firstMatch.tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.keyboards.firstMatch)
        waitForExpectations(timeout: 5)
        XCTAssertEqual(field.value as? String, "ことば")
        field.tap(); XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.buttons["次へ"].tap()
        XCTAssertTrue(app.textFields["意味を入力"].waitForExistence(timeout: 5))
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = "Keyboard dismissal"; attachment.lifetime = .keepAlways; add(attachment)
    }
}
