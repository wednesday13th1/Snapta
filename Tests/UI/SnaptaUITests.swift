import XCTest

final class SnaptaUITests: XCTestCase {
    let app = XCUIApplication(bundleIdentifier: "com.snapta.uiqa")
    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchArguments = ["-snapta.interface.tutorial.v1", "YES", "-snapta.karuta.isMuted", "NO"]
        app.launchEnvironment["SNAPTA_UI_TESTING"] = "1"
        app.launch()
    }
    func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    func waitLabel(_ id: String, _ value: String, timeout: Double = 15) {
        let element = app.descendants(matching: .any)[id].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 3))
        expectation(for: NSPredicate(format: "label == %@", value), evaluatedWith: element)
        waitForExpectations(timeout: timeout)
    }
    func testSpeechSettings() {
        capture("Discover")
        app.buttons["コレクション"].tap()
        app.buttons["その他"].tap(); app.buttons["音声"].tap()
        XCTAssertTrue(app.buttons["聞く"].waitForExistence(timeout: 5))
        let state = app.descendants(matching: .any)["speech.state"].firstMatch
        func preview(_ label: String = "聞く") {
            let before = Int(state.value as? String ?? "0") ?? 0
            app.buttons[label].tap()
            expectation(for: NSPredicate(format: "value == %@", String(before + 1)), evaluatedWith: state)
            waitForExpectations(timeout: 25)
            XCTAssertEqual(state.label, "停止中")
            XCTAssertFalse(app.staticTexts["再生できませんでした"].exists)
        }
        capture("Speech Japanese")
        preview()
        app.sliders["speech.rate"].adjust(toNormalizedSliderPosition: 0.9)
        preview()
        app.segmentedControls["speech.language"].buttons["英語"].tap()
        XCTAssertEqual(app.textFields["比較する言葉"].value as? String, "reflection")
        preview(); capture("Speech English speed changed")
        app.buttons["聞く"].tap()
        app.segmentedControls["speech.language"].buttons["日本語"].tap()
        waitLabel("speech.state", "停止中")
        app.buttons["もっと"].tap()
        if !app.buttons["変更前"].isHittable { app.swipeUp() }
        preview("変更前")
    }
    func testGameReplay() {
        app.buttons["カルタ"].tap(); app.buttons["あそぶ"].tap()
        let replay = app.buttons["game.replay"]
        XCTAssertTrue(replay.waitForExistence(timeout: 10))
        waitLabel("game.speech.state", "停止中", timeout: 25)
        for _ in 0..<3 { replay.tap() }
        waitLabel("game.speech.state", "停止中", timeout: 25)
        XCTAssertTrue(app.staticTexts["札をとる"].exists)
        XCTAssertFalse(app.buttons["読み札を見る"].exists)
        capture("Game after replay")
        app.buttons["音声をミュート"].tap()
        for _ in 0..<8 {
            if app.staticTexts["結果"].exists { break }
            let labels = app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "の札")).allElementsBoundByIndex.map(\.label)
            XCTAssertFalse(labels.isEmpty)
            for label in labels {
                if app.staticTexts["結果"].exists { break }
                let card = app.buttons[label]
                if !card.exists { continue }
                card.tap()
                let removed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: card)
                if XCTWaiter.wait(for: [removed], timeout: 2) == .completed { break }
            }
        }
        XCTAssertTrue(app.staticTexts["結果"].waitForExistence(timeout: 10))
        capture("Game result")
    }
    func testAIAndTutorial() {
        app.buttons["新しい言葉を追加"].tap(); app.buttons["AIでつくる"].tap()
        XCTAssertTrue(app.textFields["テーマ"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["つくる"].exists)
        XCTAssertFalse(app.buttons["つくる"].isEnabled)
        XCTAssertFalse(app.switches["未確認のことばも探す"].isHittable)
        capture("AI minimal input")
        app.terminate(); app.launchArguments = ["-snapta.interface.tutorial.v1", "NO"]; app.launch()
        XCTAssertTrue(app.staticTexts["右で保存"].waitForExistence(timeout: 10))
        capture("Animated tutorial")
        app.buttons["次へ"].tap(); app.buttons["次へ"].tap(); app.buttons["はじめる"].tap()
        XCTAssertTrue(app.buttons["コレクション"].waitForExistence(timeout: 5))
    }
    func testCreationStartsWithPhoto() {
        app.buttons["新しい言葉を追加"].tap(); app.buttons["自分でつくる"].tap()
        XCTAssertTrue(app.staticTexts["写真"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.textFields["言葉を入力"].exists)
        capture("Photo first")
        app.buttons["写真を選ぶ"].tap()
        XCTAssertTrue(app.images.matching(identifier: "PXGGridLayout-Info").firstMatch.waitForExistence(timeout: 25))
        app.images.matching(identifier: "PXGGridLayout-Info").firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        if app.buttons["選択"].waitForExistence(timeout: 3) { app.buttons["選択"].tap() }
        XCTAssertTrue(app.buttons["次へ"].waitForExistence(timeout: 10))
        app.buttons["次へ"].tap()
        let word = app.textFields["言葉を入力"]; word.tap(); word.typeText("テストの写真")
        app.buttons["次へ"].tap()
        let meaning = app.textFields["意味を入力"]; meaning.tap(); meaning.typeText("自分で選んだ写真のカード。")
        app.buttons.matching(NSPredicate(format: "label == %@", "閉じる")).allElementsBoundByIndex.last!.tap()
        app.buttons["次へ"].tap()
        XCTAssertTrue(app.staticTexts["自分だけに保存"].exists)
        capture("Ready to save")
        app.buttons["create.save"].tap()
        XCTAssertTrue(app.buttons["元に戻す"].waitForExistence(timeout: 5))
        capture("Saved card")
        app.buttons["元に戻す"].tap()
        XCTAssertFalse(app.buttons["元に戻す"].exists)
    }
}
