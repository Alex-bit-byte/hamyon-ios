import StoreKitTest
import XCTest

/// The subscription screen with the products of `Hamyon.storekit`.
final class PlusUITests: XCTestCase {
    func testBuyingFromSettings() throws {
        continueAfterFailure = false
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let session = try SKTestSession(contentsOf: root.appending(path: "Hamyon.storekit"))
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()

        let app = XCUIApplication()
        app.launchArguments = ["-HamyonInMemory", "-HamyonDemo", "-HamyonFree"]
        app.launch()
        XCTAssertTrue(app.buttons["Настройки"].waitForExistence(timeout: 10))
        app.buttons["Настройки"].firstMatch.tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Hamyon Плюс")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()

        let buy = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Оформить за")).firstMatch
        XCTAssertTrue(buy.waitForExistence(timeout: 10))
        XCTAssertTrue(buy.label.contains("Первый месяц бесплатно"))
        keep("Плюс: верх")
        app.swipeUp()
        keep("Плюс: цены")
        buy.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Подключён")).firstMatch.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.staticTexts["Плюс подключён"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Бесплатно до")).firstMatch.exists)
        app.swipeUp()
        keep("Плюс: подключён")

        // Cancelled during the free month: the open screen says so, and Plus stays on.
        let begun = try XCTUnwrap(session.allTransactions().first)
        try session.disableAutoRenewForTransaction(identifier: begun.identifier)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Подписка отменена")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Плюс подключён"].exists)
        keep("Плюс: отменён")
        session.clearTransactions()
    }

    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
