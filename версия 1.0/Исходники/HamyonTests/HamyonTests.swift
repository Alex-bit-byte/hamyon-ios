import Foundation
import Testing
@testable import Hamyon

/// A small book: base TJS, a cash account, a USD card, one expense and one income category.
private func sample() -> (Book, cash: UUID, card: UUID, food: UUID, salary: UUID) {
    var book = Book()
    book.isSetUp = true
    book.baseCurrency = "TJS"
    book.currencies = [Currency(code: "TJS", rate: 1), Currency(code: "USD", rate: 10)]
    let cash = Account(name: "Наличные", currency: "TJS", initialBalance: 100_00)
    let card = Account(name: "Карта", kind: .card, currency: "USD", initialBalance: 50_00)
    book.accounts = [cash, card]
    let food = Category(name: "Продукты", icon: "cart", color: 0)
    let shop = Category(name: "Рынок", parentID: food.id, icon: "carrot", color: 0)
    let salary = Category(name: "Зарплата", kind: .income, icon: "briefcase", color: 1)
    book.categories = [food, shop, salary]
    return (book, cash.id, card.id, food.id, salary.id)
}

private func date(_ text: String) -> Date {
    var calendar = AppCalendar.current
    calendar.timeZone = .current
    let parts = text.split(separator: "-").compactMap { Int($0) }
    return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))!
}

struct MoneyTests {
    @Test func parsesCommonInput() {
        #expect(Money.parse("1500") == 150000)
        #expect(Money.parse("1 500,5") == 150050)
        #expect(Money.parse("1500.05") == 150005)
        #expect(Money.parse("0,1") == 10)
        #expect(Money.parse("") == nil)
        #expect(Money.parse("-5") == nil)
        #expect(Money.parse("1,234") == nil)
        #expect(Money.parse("12a") == nil)
        #expect(Money.parse("1.2.3") == nil)
    }

    @Test func sanitizeKeepsOnlyAnAmount() {
        #expect(Money.sanitize("12a3б") == "123")
        #expect(Money.sanitize("1 500.555") == "1500,55")
        #expect(Money.sanitize(",5") == "0,5")
        #expect(Money.sanitize("1,2,3") == "1,23")
        #expect(Money.sanitize("10.951234", decimals: 6) == "10,951234")
        #expect(Money.sanitize("abc") == "")
        #expect(Money.parse(Money.sanitize("7 8,9x")) == 78_90)
    }

    @Test func editableRoundTrips() {
        for value: Minor in [1, 10, 99, 100, 150050, 150005, 123456789] {
            #expect(Money.parse(Money.editable(value)) == value)
        }
        #expect(Money.editable(0) == "")
        #expect(Money.editable(-150050) == "-1500,5")
    }

    @Test func formatsWithSymbol() {
        let text = Money.format(150000, "TJS")
        #expect(text.hasSuffix("смн"))
        #expect(text.contains("500"))
        #expect(Money.format(5, "USD", sign: true).hasPrefix("+"))
    }
}

struct BalanceTests {
    @Test func expensesIncomeAndTransfers() {
        var (book, cash, card, food, salary) = sample()
        book.records = [
            Record(type: .expense, amount: 30_00, accountID: cash, categoryID: food, date: date("2026-11-02")),
            Record(type: .income, amount: 200_00, accountID: cash, categoryID: salary, date: date("2026-11-03")),
            Record(type: .transfer, amount: 100_00, accountID: cash, toAccountID: card, toAmount: 10_00, date: date("2026-11-04")),
        ]
        #expect(book.balance(of: cash) == 100_00 - 30_00 + 200_00 - 100_00)
        #expect(book.balance(of: card) == 50_00 + 10_00)
        // 170 TJS + 60 USD × 10
        #expect(book.totalBalance() == 170_00 + 600_00)
        // Before the transfer day.
        #expect(book.balance(of: card, at: date("2026-11-04").startOfDay) == 50_00)
    }

    @Test func excludedAndArchivedAccountsLeaveTheTotal() {
        var (book, cash, card, _, _) = sample()
        book.accounts[1].excludedFromStats = true
        #expect(book.totalBalance() == 100_00)
        book.accounts[1].excludedFromStats = false
        book.accounts[0].archived = true
        #expect(book.totalBalance() == 500_00)
        _ = (cash, card)
    }

    @Test func transfersAreNotIncomeOrExpense() {
        var (book, cash, card, _, _) = sample()
        book.records = [Record(type: .transfer, amount: 10_00, accountID: cash, toAccountID: card, date: date("2026-11-04"))]
        let month = Period(mode: .month, anchor: date("2026-11-10")).range
        #expect(book.total(.expense, in: month) == 0)
        #expect(book.total(.income, in: month) == 0)
        #expect(book.net(book.records) == 0)
    }
}

struct FilterAndStatisticsTests {
    @Test func filterBySubcategoryTextAndLabel() {
        var (book, cash, _, food, _) = sample()
        let market = book.categories[1].id
        let label = RecordLabel(name: "Отпуск")
        book.labels = [label]
        book.records = [
            Record(type: .expense, amount: 5_00, accountID: cash, categoryID: market, date: date("2026-11-02"), note: "Яблоки"),
            Record(type: .expense, amount: 7_00, accountID: cash, categoryID: food, date: date("2026-11-03"), labelIDs: [label.id]),
            Record(type: .expense, amount: 9_00, accountID: cash, categoryID: nil, date: date("2026-10-03")),
        ]
        #expect(book.records(matching: RecordFilter(categoryIDs: [food])).count == 2)
        #expect(book.records(matching: RecordFilter(text: "ябл")).count == 1)
        #expect(book.records(matching: RecordFilter(labelIDs: [label.id])).count == 1)
        let november = Period(mode: .month, anchor: date("2026-11-15")).range
        #expect(book.records(matching: RecordFilter(range: november)).count == 2)
    }

    @Test func structureGroupsSubcategoriesUnderTheirParent() {
        var (book, cash, card, food, _) = sample()
        let market = book.categories[1].id
        book.records = [
            Record(type: .expense, amount: 30_00, accountID: cash, categoryID: market, date: date("2026-11-02")),
            Record(type: .expense, amount: 1_00, accountID: card, categoryID: food, date: date("2026-11-02")),
            Record(type: .expense, amount: 60_00, accountID: cash, categoryID: nil, date: date("2026-11-02")),
        ]
        let shares = book.structure(.expense, in: Period(mode: .month, anchor: date("2026-11-02")).range)
        #expect(shares.count == 2)
        // 60 without a category, 30 + 1 USD × 10 = 40 for the food group.
        #expect(shares[0].category == nil && shares[0].amount == 60_00)
        #expect(shares[1].category?.id == food && shares[1].amount == 40_00)
        #expect(abs(shares.map(\.share).reduce(0, +) - 1) < 0.0001)
    }

    @Test func changeAgainstPreviousPeriod() {
        #expect(Book.change(current: 1000, previous: 800) == 25)
        #expect(Book.change(current: 600, previous: 800) == -25)
        #expect(Book.change(current: 50, previous: -100) == 150)
        #expect(Book.change(current: 10, previous: 0) == nil)
    }

    @Test func customPeriodIncludesItsLastDayAndShiftsByItsLength() {
        let period = Period.custom(from: date("2026-11-10"), to: date("2026-11-03"))
        #expect(period.range.days == 8)
        #expect(period.range.contains(date("2026-11-10")))
        #expect(!period.range.contains(date("2026-11-11")))
        let before = period.shifted(by: -1)
        #expect(before.range.start == date("2026-10-26").startOfDay)
        #expect(before.range.days == 8)
    }

    @Test func cashFlowHasADayPerDayOfTheMonth() {
        var (book, cash, _, food, salary) = sample()
        book.records = [
            Record(type: .expense, amount: 10_00, accountID: cash, categoryID: food, date: date("2026-02-03")),
            Record(type: .income, amount: 50_00, accountID: cash, categoryID: salary, date: date("2026-02-03")),
        ]
        let points = book.cashFlow(in: Period(mode: .month, anchor: date("2026-02-10")))
        #expect(points.count == 28)
        #expect(points[2].expense == 10_00 && points[2].income == 50_00)
        let year = book.cashFlow(in: Period(mode: .year, anchor: date("2026-02-10")))
        #expect(year.count == 12)
    }
}

struct BudgetTests {
    @Test func spentCountsMatchingExpensesOnly() {
        var (book, cash, card, food, salary) = sample()
        let budget = Budget(name: "Еда", amount: 100_00, categoryIDs: [food])
        book.budgets = [budget]
        let market = book.categories[1].id
        book.records = [
            Record(type: .expense, amount: 20_00, accountID: cash, categoryID: market, date: date("2026-11-02")),
            Record(type: .expense, amount: 1_00, accountID: card, categoryID: food, date: date("2026-11-03")),
            Record(type: .expense, amount: 50_00, accountID: cash, categoryID: nil, date: date("2026-11-03")),
            Record(type: .income, amount: 99_00, accountID: cash, categoryID: salary, date: date("2026-11-03")),
            Record(type: .expense, amount: 70_00, accountID: cash, categoryID: food, date: date("2026-10-30")),
        ]
        let status = book.status(of: budget, at: date("2026-11-20"))
        #expect(status.spent == 30_00)
        #expect(status.remaining == 70_00)
    }

    @Test func predictionAddsPlannedAndUsualSpending() {
        var (book, cash, _, food, _) = sample()
        let budget = Budget(name: "Еда", amount: 300_00, categoryIDs: [food])
        book.budgets = [budget]
        // Three past months of 90 each, so the usual month is 90.
        for month in ["2026-08-10", "2026-09-10", "2026-10-10"] {
            book.records.append(Record(type: .expense, amount: 90_00, accountID: cash, categoryID: food, date: date(month)))
        }
        book.records.append(Record(type: .expense, amount: 10_00, accountID: cash, categoryID: food, date: date("2026-11-02")))
        book.planned = [PlannedPayment(name: "Доставка", amount: 25_00, accountID: cash, categoryID: food,
                                       startDate: date("2026-11-25"), repeatUnit: .month)]
        let status = book.status(of: budget, at: date("2026-11-16"))
        #expect(status.spent == 10_00)
        #expect(status.planned == 25_00)
        // 15 of 30 days are left: half of 90 is 45, below 90 − 10.
        #expect(status.usual == 45_00)
        #expect(status.predicted == 80_00)
        #expect(status.expectedBalance == 220_00)
    }

    @Test func choosingSubcategoriesForABudget() {
        var (book, _, _, food, _) = sample()
        let market = book.categories[1].id
        let shop = Category(name: "Магазин", parentID: food, icon: "basket", color: 0)
        book.categories.append(shop)
        var chosen = book.toggling(market, in: [])
        #expect(chosen == [market])
        #expect(!book.isChosen(book.category(food)!, in: chosen))
        chosen = book.toggling(shop.id, in: chosen)  // all subcategories → the parent
        #expect(chosen == [food])
        chosen = book.toggling(market, in: chosen)   // drop one from the parent
        #expect(chosen == [shop.id])
        chosen = book.toggling(food, in: chosen)     // the parent covers its children
        #expect(chosen == [food])
        #expect(book.isChosen(shop, in: chosen))
        chosen = book.toggling(food, in: chosen)
        #expect(chosen.isEmpty)
    }

    @Test func oneTimeBudgetUsesItsDates() {
        var (book, cash, _, food, _) = sample()
        let budget = Budget(name: "Отпуск", amount: 1000_00, period: .once, start: date("2026-07-01"), end: date("2026-07-10"))
        book.records = [
            Record(type: .expense, amount: 5_00, accountID: cash, categoryID: food, date: date("2026-07-10")),
            Record(type: .expense, amount: 7_00, accountID: cash, categoryID: food, date: date("2026-07-11")),
        ]
        #expect(book.status(of: budget, at: date("2026-11-01")).spent == 5_00)
    }
}

struct PlannedPaymentTests {
    @Test func monthlyOn31stFallsOnTheLastDayAndComesBack() {
        let (book, cash, _, _, _) = sample()
        let payment = PlannedPayment(name: "Аренда", amount: 1, accountID: cash, startDate: date("2026-01-31"), repeatUnit: .month)
        let calendar = AppCalendar.current
        let days = (0..<4).compactMap { book.occurrence($0, of: payment) }.map { calendar.component(.day, from: $0) }
        #expect(days == [31, 28, 31, 30])
    }

    @Test func endDateAndOneOff() {
        let (book, cash, _, _, _) = sample()
        var payment = PlannedPayment(name: "Курс", amount: 1, accountID: cash, startDate: date("2026-01-10"), repeatUnit: .week)
        payment.endDate = date("2026-01-24")
        #expect(book.occurrences(of: payment, in: .everything).count == 3)
        payment.repeatUnit = .none
        #expect(book.occurrences(of: payment, in: .everything).count == 1)
    }

    @Test func confirmSkipAndAutoConfirmAreIdempotent() {
        var (book, cash, _, food, _) = sample()
        let manual = PlannedPayment(name: "Связь", amount: 3_00, accountID: cash, categoryID: food, startDate: date("2026-11-01"))
        var auto = PlannedPayment(name: "Подписка", amount: 2_00, accountID: cash, categoryID: food, startDate: date("2026-09-05"))
        auto.autoConfirm = true
        book.planned = [manual, auto]

        let now = date("2026-11-08")
        #expect(book.duePayments(now: now).map(\.id).contains(manual.id))
        #expect(book.runAutoConfirm(now: now) == 3) // 5 Sep, 5 Oct, 5 Nov
        #expect(book.runAutoConfirm(now: now) == 0)
        #expect(book.records.filter { $0.plannedPaymentID == auto.id }.count == 3)

        book.confirm(manual.id)
        #expect(book.records.filter { $0.plannedPaymentID == manual.id }.count == 1)
        #expect(book.nextDate(of: book.planned[0]).map { AppCalendar.current.component(.month, from: $0) } == 12)
        book.skip(manual.id)
        #expect(book.records.filter { $0.plannedPaymentID == manual.id }.count == 1)
        #expect(book.planned[0].handled == 2)
        #expect(book.balance(of: cash) == 100_00 - 3 * 2_00 - 3_00)
    }
}

struct GoalAndDebtTests {
    @Test func monthlyAmountForAGoal() {
        let goal = Goal(name: "Отпуск", target: 1200_00, saved: 200_00, desiredDate: date("2027-05-08"))
        #expect(Book.monthlyNeeded(for: goal, now: date("2026-11-08")) == 166_67)
        #expect(Book.progress(of: goal) > 0.16 && Book.progress(of: goal) < 0.17)
        var reached = goal
        reached.saved = 1200_00
        #expect(Book.monthlyNeeded(for: reached, now: date("2026-11-08")) == nil)
    }

    @Test func storeKeepsGoalStateInStep() {
        let (book, _, _, _, _) = sample()
        let store = Store(fileURL: nil, book: book)
        let goal = Goal(name: "Ноутбук", target: 100_00)
        store.save(goal)
        store.addToGoal(goal.id, amount: 100_00)
        #expect(store.book.goals[0].state == .reached)
        store.addToGoal(goal.id, amount: -10_00)
        #expect(store.book.goals[0].state == .active)
        #expect(store.book.goals[0].saved == 90_00)
    }

    @Test func lentMoneyAndRepayments() {
        let (book, cash, _, _, _) = sample()
        let store = Store(fileURL: nil, book: book)
        let debt = Debt(direction: .lent, person: "Фаррух", accountID: cash, amount: 40_00, date: date("2026-11-01"))
        store.save(debt)
        #expect(store.book.balance(of: cash) == 60_00)
        #expect(store.book.remaining(debt) == 40_00)

        // Editing the amount moves the opening record with it.
        var bigger = debt
        bigger.amount = 50_00
        store.save(bigger)
        #expect(store.book.balance(of: cash) == 50_00)
        #expect(store.book.records.filter { $0.debtID == debt.id }.count == 1)

        store.addRepayment(to: debt.id, amount: 20_00, accountID: cash, date: date("2026-11-05"))
        #expect(store.book.remaining(bigger) == 30_00)
        #expect(store.book.debts[0].state == .active)
        store.addRepayment(to: debt.id, amount: 30_00, accountID: cash, date: date("2026-11-06"))
        #expect(store.book.debts[0].state == .closed)
        #expect(store.book.balance(of: cash) == 100_00)

        store.delete(debt: debt.id)
        #expect(store.book.debts.isEmpty)
        #expect(store.book.records.count == 3)
        #expect(store.book.records.allSatisfy { $0.debtID == nil })
    }

    @Test func borrowedMoneyComesIn() {
        let (book, cash, _, _, _) = sample()
        let store = Store(fileURL: nil, book: book)
        let debt = Debt(direction: .borrowed, person: "Банк", accountID: cash, amount: 40_00, date: date("2026-11-01"))
        store.save(debt)
        #expect(store.book.balance(of: cash) == 140_00)
        store.addRepayment(to: debt.id, amount: 10_00, accountID: cash, date: date("2026-11-02"))
        #expect(store.book.balance(of: cash) == 130_00)
        #expect(store.book.remaining(debt) == 30_00)
    }
}

struct StoreTests {
    @Test func deletingAnAccountRemovesItsRecordsButNotTheLastAccount() {
        var (book, cash, card, food, _) = sample()
        book.records = [
            Record(type: .expense, amount: 1_00, accountID: cash, categoryID: food, date: date("2026-11-02")),
            Record(type: .transfer, amount: 1_00, accountID: cash, toAccountID: card, date: date("2026-11-02")),
            Record(type: .expense, amount: 1_00, accountID: card, categoryID: food, date: date("2026-11-02")),
        ]
        book.budgets = [Budget(name: "B", amount: 1, accountIDs: [card, cash])]
        let store = Store(fileURL: nil, book: book)
        store.delete(account: card)
        #expect(store.book.accounts.count == 1)
        #expect(store.book.records.count == 1)
        #expect(store.book.budgets[0].accountIDs == [cash])
        store.delete(account: cash)
        #expect(store.book.accounts.count == 1)
    }

    @Test func deletingASubcategoryMovesRecordsToTheParent() {
        var (book, cash, _, food, _) = sample()
        let market = book.categories[1].id
        book.records = [Record(type: .expense, amount: 1_00, accountID: cash, categoryID: market, date: date("2026-11-02"))]
        let store = Store(fileURL: nil, book: book)
        store.delete(category: market)
        #expect(store.book.records[0].categoryID == food)
        store.delete(category: food)
        #expect(store.book.records[0].categoryID == nil)
        #expect(store.book.categories.count == 1)
    }

    @Test func savingCleansTransferFieldsAndLimitsLabels() {
        let (book, cash, card, food, _) = sample()
        let store = Store(fileURL: nil, book: book)
        let labels = (0..<7).map { _ in UUID() }
        store.save(Record(type: .expense, amount: 1, accountID: cash, toAccountID: card, toAmount: 5, categoryID: food, date: .now, labelIDs: labels))
        #expect(store.book.records[0].toAccountID == nil)
        #expect(store.book.records[0].labelIDs.count == Record.maxLabels)
        store.save(Record(type: .transfer, amount: 1, accountID: cash, toAccountID: card, categoryID: food, date: .now))
        #expect(store.book.records[1].categoryID == nil)
    }

    @Test func fileRoundTripAndCorruptFileIsSetAside() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("hamyon.json")

        let store = Store(fileURL: url)
        store.setUp(base: "USD")
        let account = store.book.accounts[0].id
        store.save(Record(type: .expense, amount: 12_34, accountID: account, date: date("2026-11-02"), note: "Тест"))
        let reopened = Store(fileURL: url)
        #expect(reopened.book == store.book)
        #expect(reopened.book.baseCurrency == "USD")

        try Data("{ not json".utf8).write(to: url)
        let broken = Store(fileURL: url)
        #expect(broken.loadProblem != nil)
        #expect(!broken.book.isSetUp)
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(files.contains { $0.hasPrefix("hamyon.corrupt-") })
    }

    @Test func freshBookHasCategoriesAndACashAccount() {
        let book = DefaultData.book(base: "TJS")
        #expect(book.accounts.count == 1)
        #expect(!book.topCategories(.expense).isEmpty)
        #expect(!book.topCategories(.income).isEmpty)
        #expect(book.categories.contains { $0.parentID != nil })
    }

    @Test func csvEscapesSeparators() {
        #expect(CSVExport.escape("просто") == "просто")
        #expect(CSVExport.escape("а;б") == "\"а;б\"")
        #expect(CSVExport.escape("он сказал \"да\"") == "\"он сказал \"\"да\"\"\"")
        var (book, cash, _, food, _) = sample()
        book.records = [Record(type: .expense, amount: 1_50, accountID: cash, categoryID: food, date: date("2026-11-02"), note: "кофе; булка")]
        let lines = CSVExport.records(book).split(separator: "\n")
        #expect(lines.count == 2)
        #expect(lines[1].contains("\"-1,5\""))
        #expect(lines[1].contains("\"кофе; булка\""))
    }
}
