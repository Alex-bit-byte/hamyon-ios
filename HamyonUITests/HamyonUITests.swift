import XCTest

/// The flows of `replica/test-plan.md`, clicked through on the iPhone simulator.
/// Every test starts the app on data in memory, so nothing on the device is touched.
final class HamyonUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: Helpers

    /// A clean app past the first screen: base currency TJS, one cash account.
    private func launchFresh() {
        app = XCUIApplication()
        app.launchArguments = ["-HamyonInMemory", "-HamyonPro", "-HamyonClassicForm"]
        app.launch()
        let start = app.buttons["Начать"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertTrue(app.buttons["Новая запись"].waitForExistence(timeout: 5))
    }

    /// The app with three months of sample data.
    private func launchDemo() {
        app = XCUIApplication()
        app.launchArguments = ["-HamyonInMemory", "-HamyonDemo", "-HamyonPro", "-HamyonClassicForm"]
        app.launch()
        XCTAssertTrue(app.buttons["Новая запись"].waitForExistence(timeout: 5))
    }

    private func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func count(buttonsContaining text: String) -> Int {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).count
    }

    private func text(containing text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// Types an amount on the app's own keypad.
    private func typeOnKeypad(_ digits: String) {
        // Forms with a name open on the name; Return moves on to the amount.
        if !app.buttons["1"].waitForExistence(timeout: 1.5), app.keyboards.count > 0 {
            app.typeText("\n")
        }
        // A tap elsewhere on the form (the type switch, say) puts the keypad away; the amount brings it back.
        if !app.buttons["1"].exists, button(containing: "Сумма").exists {
            button(containing: "Сумма").tap()
        }
        for key in digits {
            let button = app.buttons[String(key)]
            XCTAssertTrue(button.waitForExistence(timeout: 3), "клавиша \(key)")
            button.tap()
        }
    }

    private func tab(_ title: String) {
        let item = app.tabBars.buttons[title]
        XCTAssertTrue(item.waitForExistence(timeout: 3))
        item.tap()
    }

    private func save() {
        let save = app.navigationBars.buttons["Сохранить"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 3))
        save.tap()
    }

    /// Adds an expense on the cash account from the home screen.
    private func addExpense(_ amount: String, category: String, subcategory: String? = nil) {
        app.buttons["Новая запись"].tap()
        typeOnKeypad(amount)
        button(containing: "Категория").tap()
        app.buttons[category].tap()
        if let subcategory {
            XCTAssertTrue(app.buttons[subcategory].waitForExistence(timeout: 3))
            app.buttons[subcategory].tap()
        }
        XCTAssertTrue(button(containing: subcategory ?? category).waitForExistence(timeout: 3))
        save()
    }

    // MARK: F01 Record an expense

    func testF01H1_addExpenseUpdatesBalance() {
        launchFresh()
        addExpense("450", category: "Продукты", subcategory: "Рынок")
        XCTAssertTrue(button(containing: "Рынок").waitForExistence(timeout: 3), "запись видна в последних")
        XCTAssertTrue(button(containing: "Наличные").label.contains("450"), "баланс Наличных уменьшился")
    }

    func testF01E1_zeroAmountIsRefused() {
        launchFresh()
        app.buttons["Новая запись"].tap()
        save()
        XCTAssertTrue(app.alerts["Проверьте запись"].waitForExistence(timeout: 3))
        app.alerts.buttons["Понятно"].tap()
        app.navigationBars.buttons["Отмена"].tap()
        XCTAssertEqual(count(buttonsContaining: "Без категории"), 0)
    }

    func testF01E3_longNoteWithEmojiIsSaved() {
        launchFresh()
        app.buttons["Новая запись"].tap()
        typeOnKeypad("12")
        app.buttons["Готово"].tap()
        button(containing: "Категория").tap()
        app.buttons["Прочее"].tap()
        let details = app.buttons["Подробности"].exists ? app.buttons["Подробности"] : app.staticTexts["Подробности"]
        details.tap()
        let note = app.textFields["Заметка"].exists ? app.textFields["Заметка"] : app.textViews["Заметка"]
        XCTAssertTrue(note.waitForExistence(timeout: 3))
        note.tap()
        let long = "Ёлка 🎄 и подарки для всей семьи, " + String(repeating: "очень длинная заметка ", count: 8)
        note.typeText(long)
        save()
        XCTAssertTrue(button(containing: "Ёлка 🎄").waitForExistence(timeout: 3))
    }

    func testF01E4_doubleTapOnSaveMakesOneRecord() {
        launchFresh()
        app.buttons["Новая запись"].tap()
        typeOnKeypad("7")
        button(containing: "Категория").tap()
        app.buttons["Прочее"].tap()
        let save = app.navigationBars.buttons["Сохранить"].firstMatch
        save.tap()
        if save.exists && save.isHittable { save.tap() }
        XCTAssertTrue(button(containing: "Прочее").waitForExistence(timeout: 3))
        tab("Записи")
        XCTAssertEqual(count(buttonsContaining: "Прочее"), 1)
    }

    func testF01E5_cancelSavesNothing() {
        launchFresh()
        app.buttons["Новая запись"].tap()
        typeOnKeypad("99")
        app.navigationBars.buttons["Отмена"].tap()
        tab("Записи")
        XCTAssertTrue(text(containing: "Записей пока нет").waitForExistence(timeout: 3))
    }

    // MARK: F02 Transfer

    func testF02N1_transferNeedsADestination() {
        launchFresh()
        app.buttons["Новая запись"].tap()
        app.buttons["Перевод"].tap()
        typeOnKeypad("5")
        save()
        XCTAssertTrue(app.alerts["Проверьте запись"].waitForExistence(timeout: 3))
    }

    // MARK: F03 Statistics

    func testF03H1_categoryOpensItsRecords() {
        launchDemo()
        tab("Статистика")
        let rent = button(containing: "Жильё")
        XCTAssertTrue(rent.waitForExistence(timeout: 5))
        rent.tap()
        XCTAssertTrue(app.navigationBars["Жильё"].waitForExistence(timeout: 3))
    }

    func testF03E1_emptyPeriodShowsAHint() {
        launchFresh()
        tab("Статистика")
        XCTAssertTrue(text(containing: "Трат нет").waitForExistence(timeout: 3))
    }

    // MARK: F04 Budget

    func testF04H1_newBudgetAppearsInPlans() {
        launchFresh()
        tab("Планы")
        button(containing: "Бюджеты").tap()
        app.buttons["Новый бюджет"].firstMatch.tap()
        typeOnKeypad("2500")
        app.buttons["Готово"].tap()
        let name = app.textFields["Название"]
        XCTAssertTrue(name.waitForExistence(timeout: 3))
        name.tap()
        name.typeText("Еда")
        button(containing: "Продукты").tap()
        XCTAssertTrue(button(containing: "Рынок").waitForExistence(timeout: 3), "подкатегории раскрылись")
        save()
        XCTAssertTrue(text(containing: "Осталось").waitForExistence(timeout: 3))
    }

    func testF04N1_budgetWithoutNameIsRefused() {
        launchFresh()
        tab("Планы")
        button(containing: "Бюджеты").tap()
        app.buttons["Новый бюджет"].firstMatch.tap()
        typeOnKeypad("100")
        save()
        XCTAssertTrue(app.alerts["Проверьте бюджет"].waitForExistence(timeout: 3))
    }

    // MARK: F05 Planned payment

    func testF05H1_confirmADuePayment() {
        launchDemo()
        tab("Планы")
        // The due payment is confirmed under its own row in the payments list, not on the Plans screen.
        XCTAssertFalse(app.buttons["Записать"].exists)
        button(containing: "Платежи").tap()
        let record = app.buttons["Записать"].firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        record.tap()
        XCTAssertFalse(app.buttons["Записать"].waitForExistence(timeout: 2))
        tab("Записи")
        XCTAssertTrue(button(containing: "Мобильная связь").waitForExistence(timeout: 3))
    }

    // MARK: F06 Goal

    func testF06H1_goalFillsThenIsTakenOutAndRepeated() {
        launchFresh()
        tab("Планы")
        button(containing: "Цели").tap()
        app.buttons["Новая цель"].firstMatch.tap()
        typeOnKeypad("1000")
        app.buttons["Готово"].tap()
        let name = app.textFields["Название"]
        name.tap()
        name.typeText("Ноутбук")
        save()
        // The button to add money is in plain sight under the goal.
        let deposit = button(containing: "Внести в цель")
        XCTAssertTrue(deposit.waitForExistence(timeout: 3))
        deposit.tap()
        typeOnKeypad("1000")
        app.navigationBars.buttons["Готово"].tap()
        // Full: the button takes money out now, and the goal is not finished yet.
        let withdraw = button(containing: "Снять с цели")
        XCTAssertTrue(withdraw.waitForExistence(timeout: 3))
        XCTAssertFalse(text(containing: "Достигнутые").exists)
        withdraw.tap()
        let everything = button(containing: "Снять полностью")
        XCTAssertTrue(everything.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Внести"].exists, "в окне заполненной цели нет «Внести»")
        everything.tap()
        XCTAssertTrue(text(containing: "Достигнутые").waitForExistence(timeout: 3))
        // No buttons under a reached goal: repeating and deleting are in its long-press menu.
        XCTAssertFalse(app.buttons["Повторить"].exists)
        button(containing: "Ноутбук").press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Удалить"].waitForExistence(timeout: 3))
        app.buttons["Повторить"].tap()
        XCTAssertTrue(button(containing: "Внести в цель").waitForExistence(timeout: 3))
    }

    // MARK: F07 Debt

    func testF07H1_lentMoneyComesBack() {
        launchFresh()
        tab("Планы")
        button(containing: "Долги").tap()
        app.buttons["Новый долг"].firstMatch.tap()
        typeOnKeypad("500")
        app.buttons["Готово"].tap()
        let person = app.textFields["Кому"]
        person.tap()
        person.typeText("Фаррух")
        save()
        button(containing: "Фаррух").tap()
        button(containing: "Получить часть долга").tap()
        app.buttons["Получили всё"].tap()
        save()
        XCTAssertTrue(button(containing: "Открыть снова").waitForExistence(timeout: 3), "долг закрыт")
    }

    // MARK: F08 New account

    func testF08H1_newAccountTile() {
        launchFresh()
        app.buttons["Добавить счёт"].tap()
        typeOnKeypad("1000")
        app.buttons["Готово"].tap()
        let name = app.textFields["Название"]
        name.tap()
        name.typeText("Карта")
        save()
        let tile = button(containing: "Карта")
        XCTAssertTrue(tile.waitForExistence(timeout: 3))
        // Grouping uses a non-breaking space, so compare digits only.
        let digits = tile.label.filter { !$0.isWhitespace }
        XCTAssertTrue(digits.contains("1000"), tile.label)
    }

    func testF08N1_accountWithoutNameIsRefused() {
        launchFresh()
        app.buttons["Добавить счёт"].tap()
        save()
        XCTAssertTrue(app.alerts["Проверьте счёт"].waitForExistence(timeout: 3))
    }

    // MARK: F09 Search

    func testF09H1_searchByPayee() {
        launchDemo()
        tab("Записи")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 3))
        search.tap()
        search.typeText("Кофейня")
        XCTAssertTrue(button(containing: "Кофейня").waitForExistence(timeout: 3))
        XCTAssertEqual(count(buttonsContaining: "Такси"), 0)
    }

    func testF09E1_searchWithoutMatches() {
        launchDemo()
        tab("Записи")
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("ничего такого нет")
        XCTAssertTrue(text(containing: "Ничего не найдено").waitForExistence(timeout: 3))
    }

    // MARK: Whole app

    func testX1_everyTabOpens() {
        launchDemo()
        for (tabTitle, marker) in [("Записи", "Доходы"), ("Статистика", "Потрачено за период"), ("Планы", "Бюджеты сейчас"), ("Главная", "Общий баланс")] {
            tab(tabTitle)
            XCTAssertTrue(text(containing: marker).waitForExistence(timeout: 3) || button(containing: marker).exists, "\(tabTitle): \(marker)")
        }
    }

    func testX2_voiceOverLabels() {
        launchFresh()
        XCTAssertTrue(app.buttons["Новая запись"].exists)
        app.buttons["Новая запись"].tap()
        XCTAssertTrue(app.buttons["Стереть"].waitForExistence(timeout: 3), "клавиша стирания подписана")
        XCTAssertTrue(button(containing: "Сумма").exists, "поле суммы подписано")
    }

    /// Every row of the settings opens its own screen, and Home brings the user back.
    func testSettingsRowsOpenTheirScreens() {
        launchDemo()
        app.buttons["Настройки"].firstMatch.tap()
        let rows: [(row: String, screen: String)] = [
            ("Общие", "Копейки в суммах"), ("Тема", "Режим"), ("Быстрый доступ", "Зажмите"), ("Счета", "Наличные"), ("Валюты", "Основная"),
            ("Категории", "Расходы"), ("Метки", "Метки группируют"), ("Шаблоны", "nav:Шаблоны"),
            ("Уведомления", "Плановые платежи"), ("Безопасность", "Требовать вход при запуске"), ("Данные", "Резервная копия"),
        ]
        for (row, screen) in rows {
            let link = button(containing: row)
            XCTAssertTrue(link.waitForExistence(timeout: 3), "строка \(row)")
            link.tap()
            let marker = screen.hasPrefix("nav:")
                ? app.navigationBars[String(screen.dropFirst(4))]
                : app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", screen)).firstMatch
            XCTAssertTrue(marker.waitForExistence(timeout: 3), "\(row): экран не открылся (нет «\(screen)»)")
            app.navigationBars.buttons.firstMatch.tap()
        }
        // The home widgets open as a panel.
        let widgets = button(containing: "Виджеты")
        for _ in 0..<3 where !widgets.isHittable { app.swipeDown() }
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Виджеты")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["На главной"].waitForExistence(timeout: 3), "виджеты главной")
    }

    /// The bell on Home and the "More" tab lead to their screens.
    func testBellAndMoreTabOpen() {
        launchDemo()
        app.buttons["Уведомления"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Настроить уведомления"].waitForExistence(timeout: 3) || app.buttons["Настроить уведомления"].waitForExistence(timeout: 3), "экран уведомлений")
        app.navigationBars.buttons.firstMatch.tap()
        tab("Главная")
        app.buttons["Настройки"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Настройки"].waitForExistence(timeout: 3), "настройки с главной")
        button(containing: "О приложении").tap()
        XCTAssertTrue(app.staticTexts["Версия"].waitForExistence(timeout: 3), "о приложении")
    }

    // MARK: Added with notifications, categories, overview

    func testF01N2_recordWithoutACategoryIsRefused() {
        launchFresh()
        app.buttons["Новая запись"].tap()
        typeOnKeypad("50")
        app.buttons["Готово"].tap()
        save()
        let alert = app.alerts["Проверьте запись"]
        XCTAssertTrue(alert.waitForExistence(timeout: 3))
        XCTAssertTrue(alert.staticTexts["Выберите категорию."].exists)
    }

    func testF01E6_switchingTypeKeepsTheKeypad() {
        launchFresh()
        app.buttons["Новая запись"].tap()
        XCTAssertTrue(app.buttons["1"].waitForExistence(timeout: 3))
        for type in ["Доход", "Перевод", "Расход"] {
            app.buttons[type].firstMatch.tap()
            XCTAssertTrue(app.buttons["1"].waitForExistence(timeout: 2), "клавиатура осталась после «\(type)»")
        }
    }

    func testF05N1_plannedPaymentWithoutACategoryIsRefused() {
        launchFresh()
        tab("Планы")
        button(containing: "Платежи").tap()
        app.buttons["Новый платёж"].firstMatch.tap()
        app.typeText("Связь\n")
        typeOnKeypad("30")
        app.buttons["Готово"].tap()
        save()
        XCTAssertTrue(app.alerts["Проверьте платёж"].waitForExistence(timeout: 3))
    }

    func testF05E1_confirmedPaymentCanBeTakenBack() {
        launchDemo()
        tab("Планы")
        button(containing: "Платежи").tap()
        app.buttons["Записать"].firstMatch.tap()
        // Open the payment that was just recorded and take the record back.
        button(containing: "Мобильная связь").tap()
        let undo = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Отменить запись")).firstMatch
        for _ in 0..<4 where !undo.exists { app.swipeUp() }
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        undo.tap()
        XCTAssertFalse(undo.waitForExistence(timeout: 2))
        app.navigationBars.buttons["Отмена"].tap()
        XCTAssertTrue(app.buttons["Записать"].firstMatch.waitForExistence(timeout: 3), "платёж снова ждёт подтверждения")
    }

    func testN1_notificationsListStartsEmpty() {
        launchDemo()
        app.buttons["Уведомления"].tap()
        XCTAssertTrue(text(containing: "Пока ничего").waitForExistence(timeout: 3), "будущие напоминания в ленте не показываются")
        XCTAssertFalse(text(containing: "Завтра").exists)
    }

    func testS1_overviewShowsLoansBudgetAndFreeMoney() {
        launchDemo()
        tab("Статистика")
        app.buttons["Обзор"].firstMatch.tap()
        XCTAssertTrue(text(containing: "Свободные деньги").waitForExistence(timeout: 3))
        XCTAssertTrue(text(containing: "Кредиты").exists)
        XCTAssertTrue(text(containing: "Бюджет").exists)
        XCTAssertFalse(text(containing: "Остаток").exists)
    }

    func testP1_loansTileAndDemoLoan() {
        launchDemo()
        tab("Планы")
        button(containing: "Кредиты").tap()
        XCTAssertTrue(button(containing: "Автокредит").waitForExistence(timeout: 3))
    }

    /// A new record step by step: the amount, the category, the account.
    @MainActor func testStepByStepExpense() {
        let app = XCUIApplication()
        app.launchArguments = ["-HamyonInMemory", "-HamyonDemo", "-HamyonPro"]
        app.launch()
        app.buttons["Новая запись"].tap()
        XCTAssertTrue(app.buttons["4"].waitForExistence(timeout: 5))
        app.buttons["4"].tap()
        app.buttons["5"].tap()
        app.buttons["Далее"].tap()
        XCTAssertTrue(app.buttons["Продукты"].waitForExistence(timeout: 3))
        app.buttons["Продукты"].tap()
        app.buttons["Далее"].tap()
        XCTAssertTrue(app.buttons["Сохранить"].waitForExistence(timeout: 3))
        app.buttons["Сохранить"].tap()
        XCTAssertTrue(app.buttons["Новая запись"].waitForExistence(timeout: 5))
    }
}
