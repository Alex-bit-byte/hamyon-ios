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
        app.launchArguments = ["-HamyonInMemory", "-HamyonPro"]
        app.launch()
        let start = app.buttons["Начать"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertTrue(app.buttons["Новая запись"].waitForExistence(timeout: 5))
    }

    /// The app with three months of sample data.
    private func launchDemo() {
        app = XCUIApplication()
        app.launchArguments = ["-HamyonInMemory", "-HamyonDemo", "-HamyonPro"]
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

    /// The big button at the bottom of a step.
    private func next(_ title: String = "Далее") {
        let button = app.buttons[title].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 3), title)
        button.tap()
    }

    /// Types into the name field of a step.
    private func type(_ text: String, into field: String) {
        let input = app.textFields[field].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 3), field)
        input.tap()
        input.typeText(text)
    }

    /// Scrolls down until the element is on the screen: long lists make their rows only when they come near.
    private func scroll(to element: XCUIElement) {
        for _ in 0..<5 where !(element.exists && element.isHittable) { app.swipeUp() }
    }

    /// The first two steps of a new expense: the amount and the category. Stops on the account, the last step.
    private func startExpense(_ amount: String, category: String, subcategory: String? = nil) {
        app.buttons["Новая запись"].tap()
        typeOnKeypad(amount)
        next()
        for name in [category, subcategory].compactMap({ $0 }) {
            XCTAssertTrue(app.buttons[name].waitForExistence(timeout: 3), name)
            app.buttons[name].tap()
        }
        next()
        XCTAssertTrue(app.staticTexts["Откуда"].waitForExistence(timeout: 3))
    }

    // MARK: F01 Record an expense

    func testF01H1_addExpenseUpdatesBalance() {
        launchFresh()
        startExpense("450", category: "Продукты", subcategory: "Рынок")
        next("Сохранить")
        XCTAssertTrue(button(containing: "Рынок").waitForExistence(timeout: 3), "запись видна в последних")
        XCTAssertTrue(button(containing: "Наличные").label.contains("450"), "баланс Наличных уменьшился")
    }

    func testF01E1_zeroAmountIsRefused() {
        launchFresh()
        app.buttons["Новая запись"].tap()
        next()
        XCTAssertTrue(app.alerts["Проверьте запись"].waitForExistence(timeout: 3))
        app.alerts.buttons["Понятно"].tap()
        app.navigationBars.buttons["Отмена"].tap()
        XCTAssertEqual(count(buttonsContaining: "Без категории"), 0)
    }

    func testF01E3_longNoteWithEmojiIsSaved() {
        launchFresh()
        startExpense("12", category: "Прочее")
        scroll(to: app.buttons["Подробности"])
        app.buttons["Подробности"].tap()
        let note = app.textFields["Заметка"].exists ? app.textFields["Заметка"] : app.textViews["Заметка"]
        XCTAssertTrue(note.waitForExistence(timeout: 3))
        note.tap()
        let long = "Ёлка 🎄 и подарки для всей семьи, " + String(repeating: "очень длинная заметка ", count: 8)
        note.typeText(long)
        next("Сохранить")
        XCTAssertTrue(button(containing: "Ёлка 🎄").waitForExistence(timeout: 3))
    }

    func testF01E4_doubleTapOnSaveMakesOneRecord() {
        launchFresh()
        startExpense("7", category: "Прочее")
        let save = app.buttons["Сохранить"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 3))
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
        // The amount alone is not worth a question, a chosen category is.
        app.navigationBars.buttons["Отмена"].tap()
        XCTAssertTrue(app.navigationBars.buttons["Отмена"].waitForNonExistence(timeout: 3))
        XCTAssertFalse(text(containing: "Выйти без сохранения?").exists)
        startExpense("99", category: "Прочее")
        app.navigationBars.buttons["Назад"].tap()
        app.navigationBars.buttons["Назад"].tap()
        app.navigationBars.buttons["Отмена"].tap()
        XCTAssertTrue(app.buttons["Выйти"].firstMatch.waitForExistence(timeout: 3))
        app.buttons["Выйти"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Выйти"].firstMatch.waitForNonExistence(timeout: 3))
        tab("Записи")
        XCTAssertTrue(text(containing: "Записей пока нет").waitForExistence(timeout: 3))
    }

    // MARK: F02 Transfer

    func testF02N1_transferNeedsADestination() {
        launchFresh()
        app.buttons["Новая запись"].tap()
        app.buttons["Перевод"].tap()
        typeOnKeypad("5")
        next()
        next()
        XCTAssertTrue(app.staticTexts["Куда"].waitForExistence(timeout: 3))
        next("Сохранить")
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
        XCTAssertTrue(app.buttons["Продукты"].firstMatch.waitForExistence(timeout: 3))
        app.buttons["Продукты"].firstMatch.tap()
        XCTAssertTrue(button(containing: "Рынок").waitForExistence(timeout: 3), "подкатегории раскрылись")
        next()
        typeOnKeypad("2500")
        next()
        next("Сохранить")
        XCTAssertTrue(text(containing: "Осталось").waitForExistence(timeout: 3))
    }

    func testF04N1_budgetWithoutALimitIsRefused() {
        launchFresh()
        tab("Планы")
        button(containing: "Бюджеты").tap()
        app.buttons["Новый бюджет"].firstMatch.tap()
        next()
        XCTAssertTrue(app.buttons["1"].waitForExistence(timeout: 3))
        next()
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

    /// On the iPad the tab bar is on top and has no room for the "+".
    func testNewRecordIsInSight() {
        launchDemo()
        XCTAssertTrue(app.buttons["Новая запись"].firstMatch.isHittable, "главная")
        app.buttons["Записи"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Новая запись"].firstMatch.waitForExistence(timeout: 3), "записи")
        XCTAssertTrue(app.buttons["Новая запись"].firstMatch.isHittable, "записи")
    }

    // MARK: F06 Goal

    func testF06H1_goalFillsThenIsTakenOutAndRepeated() {
        launchFresh()
        tab("Планы")
        button(containing: "Цели").tap()
        app.buttons["Новая цель"].firstMatch.tap()
        type("Ноутбук", into: "Название")
        next()
        typeOnKeypad("1000")
        next()
        next("Сохранить")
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

    func testF06H2_goalOpensItsDescription() {
        launchDemo()
        tab("Планы")
        button(containing: "Цели").tap()
        button(containing: "Новый ноутбук").tap()
        XCTAssertTrue(text(containing: "Осталось накопить").waitForExistence(timeout: 3))
        XCTAssertFalse(app.textFields["Название"].exists)
        app.navigationBars.buttons["Изменить"].tap()
        XCTAssertTrue(app.textFields["Название"].waitForExistence(timeout: 3))
    }

    // MARK: F07 Debt

    func testF07H2_debtsAreSearchedAndShownInACalendar() {
        launchDemo()
        tab("Планы")
        button(containing: "Долги").tap()
        XCTAssertTrue(button(containing: "Фаррух").waitForExistence(timeout: 3))
        let search = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == %@", "Поиск по долгам")).firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 3))
        search.tap()
        search.typeText("zzz")
        XCTAssertTrue(text(containing: "Ничего не найдено").waitForExistence(timeout: 3))
        app.buttons["Очистить поиск"].tap()
        app.navigationBars.buttons["Календарь"].tap()
        XCTAssertTrue(button(containing: "Фаррух, Срок возврата").waitForExistence(timeout: 3))
    }

    /// A row of the nearest days turns the calendar to its month and day.
    func testF07H4_theNearestDayOpensInTheCalendar() {
        launchDemo()
        tab("Планы")
        button(containing: "Долги").tap()
        app.navigationBars.buttons["Календарь"].tap()
        XCTAssertTrue(text(containing: "Ближайшие сроки").waitForExistence(timeout: 3))
        app.buttons["Предыдущий период"].firstMatch.tap()
        app.buttons["Предыдущий период"].firstMatch.tap()
        XCTAssertFalse(button(containing: "Фаррух, Срок возврата").exists)
        button(containing: "Фаррух, Через").tap()
        // The tile starts with its date; the row under the calendar starts with the name.
        let day = button(containing: ", Фаррух, Срок возврата")
        XCTAssertTrue(day.waitForExistence(timeout: 3))
        XCTAssertTrue(day.isSelected)
        XCTAssertTrue(button(containing: "Срок возврата ·").exists, "the chosen day is under the calendar")
    }

    /// A forgiven debt stays in the calendar with a heart.
    func testF07H3_aForgivenDebtStaysInTheCalendar() {
        launchDemo()
        tab("Планы")
        button(containing: "Долги").tap()
        button(containing: "Фаррух").tap()
        button(containing: "Простить долг").tap()
        app.buttons["Простить"].firstMatch.tap()
        XCTAssertTrue(button(containing: "Открыть снова").waitForExistence(timeout: 3))
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons["Календарь"].tap()
        XCTAssertTrue(button(containing: "Фаррух, Прощён").waitForExistence(timeout: 3))
    }

    func testF07H1_lentMoneyComesBack() {
        launchFresh()
        tab("Планы")
        button(containing: "Долги").tap()
        app.buttons["Новый долг"].firstMatch.tap()
        typeOnKeypad("500")
        next()
        type("Фаррух", into: "Имя")
        next()
        next("Сохранить")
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
        next()
        type("Копилка", into: "Название")
        next()
        typeOnKeypad("1000")
        next("Создать счёт")
        let tile = button(containing: "Копилка")
        XCTAssertTrue(tile.waitForExistence(timeout: 3))
        // Grouping uses a non-breaking space, so compare digits only.
        let digits = tile.label.filter { !$0.isWhitespace }
        XCTAssertTrue(digits.contains("1000"), tile.label)
    }

    func testF08N1_accountWithoutNameIsRefused() {
        launchFresh()
        app.buttons["Добавить счёт"].tap()
        next()
        XCTAssertTrue(app.textFields["Название"].waitForExistence(timeout: 3))
        next()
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
        for (tabTitle, marker) in [("Записи", "Было"), ("Статистика", "Потрачено за период"), ("Планы", "Бюджеты сейчас"), ("Главная", "Общий баланс")] {
            tab(tabTitle)
            XCTAssertTrue(text(containing: marker).waitForExistence(timeout: 3) || button(containing: marker).exists, "\(tabTitle): \(marker)")
        }
    }

    func testX2_voiceOverLabels() {
        launchFresh()
        XCTAssertTrue(app.buttons["Новая запись"].exists)
        app.buttons["Новая запись"].tap()
        XCTAssertTrue(app.buttons["Стереть"].waitForExistence(timeout: 3), "клавиша стирания подписана")
        let amount = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Сумма")).firstMatch
        XCTAssertTrue(amount.waitForExistence(timeout: 3), "сумма подписана")
        typeOnKeypad("7")
        XCTAssertTrue((amount.value as? String)?.contains("7") == true, "сумма читается вслух")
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
            XCTAssertTrue(app.navigationBars["Настройки"].waitForExistence(timeout: 3))
            scroll(to: link)
            XCTAssertTrue(link.exists, "строка \(row)")
            link.tap()
            let marker = screen.hasPrefix("nav:")
                ? app.navigationBars[String(screen.dropFirst(4))]
                : app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", screen)).firstMatch
            if !marker.waitForExistence(timeout: 2) { scroll(to: marker) }
            XCTAssertTrue(marker.exists, "\(row): экран не открылся (нет «\(screen)»)")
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
        scroll(to: button(containing: "О приложении"))
        button(containing: "О приложении").tap()
        XCTAssertTrue(app.staticTexts["Версия"].waitForExistence(timeout: 3), "о приложении")
    }

    // MARK: Added with notifications, categories, overview

    func testF01N2_recordWithoutACategoryIsRefused() {
        launchFresh()
        app.buttons["Новая запись"].tap()
        typeOnKeypad("50")
        next()
        next()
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
        typeOnKeypad("30")
        next()
        XCTAssertTrue(text(containing: "Категория").waitForExistence(timeout: 3))
        next()
        XCTAssertTrue(app.alerts["Проверьте платёж"].waitForExistence(timeout: 3))
    }

    /// Going back from the category fills the form anew only once: what was typed before stays.
    func testF05E2_aPaymentKeepsItsEditsAfterTheCategoryIsChosen() {
        launchDemo()
        tab("Планы")
        button(containing: "Платежи").tap()
        let row = button(containing: "Аренда квартиры")
        XCTAssertTrue(row.waitForExistence(timeout: 3))
        row.tap()
        // The description first, the form behind the pencil.
        app.navigationBars.buttons["Изменить"].tap()
        let name = app.textFields["Название"]
        XCTAssertTrue(name.waitForExistence(timeout: 3))
        name.tap()
        name.typeText("7")
        button(containing: "Категория").tap()
        // The picker opens on the subcategories of the current choice.
        let repairs = app.buttons["Ремонт"]
        XCTAssertTrue(repairs.waitForExistence(timeout: 3))
        repairs.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 3))
        XCTAssertTrue((name.value as? String)?.contains("7") == true, "\(String(describing: name.value))")
        XCTAssertTrue(button(containing: "Ремонт").exists)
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
        app.navigationBars.buttons.firstMatch.tap()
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

    func testP1_loansAreSearchedAndShownInACalendar() {
        launchDemo()
        tab("Планы")
        button(containing: "Кредиты").tap()
        let search = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == %@", "Поиск по кредитам")).firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 3))
        search.tap()
        search.typeText("zzz")
        XCTAssertTrue(text(containing: "Ничего не найдено").waitForExistence(timeout: 3))
        app.buttons["Очистить поиск"].tap()
        app.navigationBars.buttons["Календарь"].tap()
        XCTAssertTrue(text(containing: "Платежи за месяц").waitForExistence(timeout: 3))
        XCTAssertTrue(button(containing: "Автокредит, Платёж").exists)
    }

    /// «Частые траты» on Home: one tap records, «Отменить» takes it back, an amount that varies is a second tap,
    /// and an expense of one's own gets a tile.
    func testP2_frequentExpenses() {
        launchDemo()
        let coffee = button(containing: "Кофе, 18")
        scroll(to: coffee)
        coffee.tap()
        let undo = app.buttons["Отменить"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        undo.tap()
        XCTAssertTrue(undo.waitForNonExistence(timeout: 3))

        button(containing: "Магазин у дома, разная").tap()
        XCTAssertTrue(text(containing: "Сколько потратили?").waitForExistence(timeout: 3))
        button(containing: "55").tap()
        XCTAssertTrue(text(containing: "Магазин у дома, 55").waitForExistence(timeout: 3))
        XCTAssertTrue(undo.waitForNonExistence(timeout: 8), "the line goes away by itself")

        button(containing: "Магазин у дома, разная").tap()
        app.buttons["Другая сумма"].firstMatch.tap()
        XCTAssertTrue(app.buttons["1"].waitForExistence(timeout: 4), "the keys open in the same window")
        app.buttons["1"].tap()
        app.buttons["Сохранить"].firstMatch.tap()
        XCTAssertTrue(text(containing: "Магазин у дома, 1").waitForExistence(timeout: 3))
        XCTAssertTrue(undo.waitForNonExistence(timeout: 8))

        let add = app.buttons["Добавить свою трату"].firstMatch
        scroll(to: add)
        add.tap()
        XCTAssertTrue(app.navigationBars["Частая трата"].waitForExistence(timeout: 3))
    }

    /// A loan taken two months ago, with automatic payments: what was paid before is not recorded again.
    func testP2_anOlderLoanDoesNotRecordItsPastPayments() {
        launchFresh()
        tab("Планы")
        button(containing: "Кредиты").tap()
        app.buttons["Новый кредит"].firstMatch.tap()
        typeOnKeypad("10000")
        next()
        type("Машина", into: "Название")
        next()
        next()
        let received = app.datePickers.firstMatch
        XCTAssertTrue(received.waitForExistence(timeout: 3))
        let paid = app.steppers.matching(NSPredicate(format: "label CONTAINS 'Уже выплачено'")).firstMatch
        XCTAssertFalse(paid.exists)
        received.buttons.firstMatch.tap()
        let back = app.buttons.matching(NSPredicate(format: "identifier CONTAINS[c] 'PreviousMonth' OR label IN {'Previous Month', 'Предыдущий месяц'}")).firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 3))
        back.tap()
        back.tap()
        app.collectionViews.buttons.matching(NSPredicate(format: "label CONTAINS '10'")).firstMatch.tap()
        // A tap beside the calendar closes it.
        let outside = app.buttons["PopoverDismissRegion"].firstMatch
        if outside.exists { outside.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap() }
        XCTAssertTrue(paid.waitForExistence(timeout: 3))
        let automatic = app.switches["Списывать самому"].firstMatch
        scroll(to: automatic)
        automatic.switches.firstMatch.tap()
        XCTAssertEqual(automatic.value as? String, "1")
        next("Сохранить")
        XCTAssertTrue(button(containing: "Машина").waitForExistence(timeout: 3))
        tab("Записи")
        XCTAssertTrue(text(containing: "Записей пока нет").waitForExistence(timeout: 3))
    }

    /// A new record step by step: the amount, the category, the account.
    /// An income asks the account before the category, and a step back keeps what was entered.
    func testF01H2_incomeStepsAndTheWayBack() {
        launchFresh()
        app.buttons["Новая запись"].tap()
        app.buttons["Доход"].firstMatch.tap()
        typeOnKeypad("300")
        next()
        XCTAssertTrue(app.staticTexts["На какой счёт"].waitForExistence(timeout: 3))
        app.navigationBars.buttons["Назад"].tap()
        XCTAssertTrue(app.buttons["1"].waitForExistence(timeout: 3))
        typeOnKeypad("5")
        next()
        next()
        XCTAssertTrue(app.buttons["Зарплата"].waitForExistence(timeout: 3))
        app.buttons["Зарплата"].tap()
        next("Сохранить")
        XCTAssertTrue(button(containing: "Зарплата").waitForExistence(timeout: 3))
        let cash = button(containing: "Наличные").label.filter { !$0.isWhitespace }
        XCTAssertTrue(cash.contains("3005"), cash)
    }

    /// An existing record opens in one form, not in steps.
    func testF01H3_editingARecord() {
        launchFresh()
        startExpense("450", category: "Прочее")
        next("Сохранить")
        let row = button(containing: "Прочее")
        XCTAssertTrue(row.waitForExistence(timeout: 3))
        row.tap()
        XCTAssertTrue(app.navigationBars.buttons["Сохранить"].waitForExistence(timeout: 3))
        button(containing: "Категория").tap()
        XCTAssertTrue(app.buttons["Транспорт"].waitForExistence(timeout: 3))
        app.buttons["Транспорт"].tap()
        let whole = app.buttons["Вся категория"]
        if whole.waitForExistence(timeout: 2) { whole.tap() }
        save()
        XCTAssertTrue(button(containing: "Транспорт").waitForExistence(timeout: 3))
        XCTAssertEqual(count(buttonsContaining: "Прочее"), 0)
    }
}
