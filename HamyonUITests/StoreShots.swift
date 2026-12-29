import XCTest

/// Pictures of the screens for the App Store page, on the demo book. Runs only when asked: see docs/development.md.
final class StoreShots: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = true
        try XCTSkipUnless(ProcessInfo.processInfo.environment["STORE_SHOTS"] != nil, "Only for the App Store page")
    }

    func testShots() {
        launch(appearance: "light")
        keep("home")

        // On the iPad the "+" is out of sight, behind the arrow of the tab bar.
        if UIDevice.current.userInterfaceIdiom == .phone {
            app.buttons["Новая запись"].firstMatch.tap()
            for key in "45" { app.buttons[String(key)].firstMatch.tap() }
            keep("record")
        }

        launch(appearance: "light")
        tab("Статистика")
        keep("statistics")

        tab("Планы")
        button("Бюджеты").tap()
        button("Еда").tap()
        keep("budget")

        launch(appearance: "light")
        tab("Планы")
        button("Кредиты").tap()
        button("Автокредит").tap()
        keep("loan")

        launch(appearance: "dark")
        tab("Записи")
        keep("dark")
    }

    /// Without the subscription, so the page shows what everyone gets.
    private func launch(appearance: String) {
        app = XCUIApplication()
        app.launchArguments = ["-HamyonInMemory", "-HamyonDemo", "-HamyonFree", "-HamyonThemeColor", "teal", "-HamyonAppearance", appearance]
        app.launch()
        XCTAssertTrue(app.buttons["Новая запись"].firstMatch.waitForExistence(timeout: 10))
    }

    private func tab(_ title: String) { app.buttons[title].firstMatch.tap() }

    private func button(_ text: String) -> XCUIElement {
        let found = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 5), text)
        return found
    }

    private func keep(_ name: String) {
        Thread.sleep(forTimeInterval: 2)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
