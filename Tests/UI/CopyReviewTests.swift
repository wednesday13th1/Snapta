import XCTest

final class CopyReviewTests: XCTestCase {
    func testAllScreens() throws { try audit(extra: false) }
    func testAdditionalScreens() throws { try audit(extra: true) }
    private func audit(extra: Bool) throws {
        let app = XCUIApplication(bundleIdentifier: "com.snapta.uiqa")
        app.launchArguments = ["-snapta.interface.tutorial.v1", "YES", "-snapta.karuta.isMuted", "YES", "-snapta.speech.rateScale.v1", "0.875"]
        app.launchEnvironment = ["SNAPTA_COPY_REVIEW":"1", "SNAPTA_UI_TESTING":"1"]
        continueAfterFailure = false; app.launch()
        let routes = extra ? ["word-library", "play-hub", "legacy-create"] : ["discover", "collection-empty", "collection", "folder", "notebook-list", "notebook-cards", "word-detail", "word-edit", "add-choice", "create-photo", "create-word", "create-meaning", "create-preview", "today", "home", "learn-meaning", "learn-photo", "camera", "saved", "ai-theme", "ai-photo", "ai-folder", "ai-review", "ai-end", "ai-empty", "discovery-card", "photo-confirm", "speech", "tutorial", "game", "result", "flashcard", "dictionary"]
        var records: [[String: Any]] = []
        for name in routes {
            let button = app.buttons["review.route." + name]
            if !button.isHittable { app.swipeUp() }
            if !button.isHittable { app.swipeUp() }
            XCTAssertTrue(button.waitForExistence(timeout: 5)); button.tap()
            let close = app.buttons["review.close"]; XCTAssertTrue(close.waitForExistence(timeout: 5))
            let screen = app.otherElements["review.screen"].firstMatch
            XCTAssertTrue(screen.waitForExistence(timeout: 5))
            let screenshot = XCTAttachment(screenshot: app.screenshot()); screenshot.name = name; screenshot.lifetime = .keepAlways; add(screenshot)
            var labels: [String] = []
            for element in screen.staticTexts.allElementsBoundByIndex {
                if element.frame.intersects(app.frame), !element.frame.isEmpty { labels.append(element.label) }
            }
            for element in screen.textFields.allElementsBoundByIndex {
                if element.frame.intersects(app.frame), let placeholder = element.placeholderValue,
                   (element.value as? String ?? "") == placeholder { labels.append(placeholder) }
            }
            records.append(["screen":name,"labels":labels])
            close.tap()
        }
        let json = try JSONSerialization.data(withJSONObject: records, options: [.prettyPrinted, .sortedKeys])
        let attachment = XCTAttachment(data: json, uniformTypeIdentifier: "public.json"); attachment.name = "visible-labels.json"; attachment.lifetime = .keepAlways; add(attachment)
    }
}
