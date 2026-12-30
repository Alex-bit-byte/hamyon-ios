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
        let text = Money.format(150000, "TJS", masked: false)
        #expect(text.hasSuffix("смн"))
        #expect(text.contains("500"))
        #expect(Money.format(5, "USD", sign: true, masked: false).hasPrefix("+"))
        #expect(Money.format(150000, "TJS", masked: true) == "••• смн")
    }
}

struct BalanceTests {
    @Test func moneyByCurrencyAddsUpToTheTotal() {
        var (book, _, card, _, _) = sample()
        let sums = book.balancesByCurrency()
        #expect(sums.map(\.currency) == ["TJS", "USD"])
        #expect(sums.reduce(0) { $0 + book.toBase($1.amount, $1.currency) } == book.totalBalance())
        // An account left out of the statistics is not in the total, so it is not here either.
        if let index = book.accounts.firstIndex(where: { $0.id == card }) { book.accounts[index].excludedFromStats = true }
        #expect(book.balancesByCurrency().map(\.currency) == ["TJS"])
    }

    @Test func aRecordDatedAheadWaitsForItsDay() {
        var (book, cash, card, food, _) = sample()
        let before = book.totalBalance()
        let tomorrow = Date.now.endOfDay
        book.records = [
            Record(type: .expense, amount: 5_00, accountID: cash, categoryID: food, date: tomorrow.addingTimeInterval(-1)),
            Record(type: .expense, amount: 20_00, accountID: cash, categoryID: food, date: tomorrow),
        ]
        // Late tonight is still today; tomorrow waits.
        #expect(book.balance(of: cash) == 95_00)
        #expect(book.totalBalance() == before - 5_00)
        #expect(book.expected(on: cash) == -20_00)
        #expect(book.expected(on: card) == nil)
        #expect(book.balance(of: cash, at: tomorrow.endOfDay) == 75_00)
        #expect(book.balanceTrend(in: Period(mode: .month)).last?.balance == book.totalBalance())
    }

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

    @Test func runningBalanceAfterEachRecord() {
        var (book, cash, card, food, salary) = sample()
        let spend = Record(type: .expense, amount: 30_00, accountID: cash, categoryID: food, date: date("2026-11-03"))
        let earn = Record(type: .income, amount: 200_00, accountID: cash, categoryID: salary, date: date("2026-11-02"))
        let move = Record(type: .transfer, amount: 50_00, accountID: cash, toAccountID: card, toAmount: 5_00, date: date("2026-11-04"))
        book.records = [spend, earn, move]
        let balances = book.runningBalances(of: cash)
        let afterEarn: Minor = 300_00, afterSpend: Minor = 270_00, afterMove: Minor = 220_00
        #expect(balances[earn.id] == afterEarn)
        #expect(balances[spend.id] == afterSpend)
        #expect(balances[move.id] == afterMove)
        let cardAfter: Minor = 55_00
        #expect(book.runningBalances(of: card)[move.id] == cardAfter)
        #expect(balances[move.id] == book.balance(of: cash))
    }

    @Test func moneyOnANewAccountIsOldIncomeOrTransfer() {
        let (book, cash, _, _, _) = sample()
        let now = date("2026-12-10")
        let new = Account(name: "Новая", currency: "USD")
        let before = book.totalBalance(at: now.endOfDay)
        // Was there before: only the starting balance.
        var old = book
        old.open(new, holding: 5_00, money: .existing, now: now)
        #expect(old.records.isEmpty)
        #expect(old.account(new.id)?.initialBalance == 5_00)
        // Income: a record, and the account starts from zero.
        var income = book
        income.open(new, holding: 5_00, money: .income, now: now)
        #expect(income.records.map(\.type) == [.income])
        let other = income.otherCategoryID(.income)
        #expect(income.records.first?.categoryID == other)
        #expect(income.account(new.id)?.initialBalance == 0)
        #expect(income.balance(of: new.id, at: now.endOfDay) == 5_00)
        // A transfer from an account in another currency: the total stays.
        var moved = book
        moved.open(new, holding: 5_00, money: .transfer(from: cash), now: now)
        #expect(moved.balance(of: cash, at: now.endOfDay) == 50_00)
        #expect(moved.balance(of: new.id, at: now.endOfDay) == 5_00)
        #expect(moved.totalBalance(at: now.endOfDay) == before)
        // An account in the red is never income.
        var owed = book
        owed.open(new, holding: -5_00, money: .income, now: now)
        #expect(owed.records.isEmpty)
        #expect(owed.account(new.id)?.initialBalance == -5_00)
    }

    @Test func aBalanceTypedByHandIsRecordedOrCorrected() {
        var (book, cash, _, food, _) = sample()
        let now = date("2026-12-10")
        book.records = [Record(type: .expense, amount: 30_00, accountID: cash, categoryID: food, date: date("2026-12-02"))]
        // 70 on the account. Corrected: no record, the starting balance moves.
        var corrected = book
        corrected.setBalance(of: cash, to: 100_00, recorded: false, now: now)
        #expect(corrected.records.count == 1)
        #expect(corrected.accounts[0].initialBalance == 130_00)
        #expect(corrected.balance(of: cash, at: now.endOfDay) == 100_00)
        // Recorded: more is income, less is an expense, the starting balance stays.
        book.setBalance(of: cash, to: 100_00, recorded: true, now: now)
        #expect(book.records.last?.type == .income)
        #expect(book.records.last?.amount == 30_00)
        #expect(book.category(book.records.last?.categoryID)?.kind == .income)
        book.setBalance(of: cash, to: 40_00, recorded: true, now: now)
        #expect(book.records.last?.type == .expense)
        #expect(book.records.last?.amount == 60_00)
        #expect(book.accounts[0].initialBalance == 100_00)
        #expect(book.balance(of: cash, at: now.endOfDay) == 40_00)
        // The same sum changes nothing.
        book.setBalance(of: cash, to: 40_00, recorded: true, now: now)
        #expect(book.records.count == 3)
    }

    @Test func periodResultAddsUp() {
        var (book, cash, card, food, salary) = sample()
        let month = DateRange(start: date("2026-11-01").startOfDay, end: date("2026-12-01").startOfDay)
        book.records = [
            Record(type: .expense, amount: 10_00, accountID: cash, categoryID: food, date: date("2026-10-20")),
            Record(type: .income, amount: 40_00, accountID: cash, categoryID: salary, date: date("2026-11-02")),
            Record(type: .expense, amount: 100_00, accountID: cash, categoryID: food, date: date("2026-11-03")),
            Record(type: .expense, amount: 5_00, accountID: cash, categoryID: food, date: date("2026-12-02")),
        ]
        // More spent than earned: the rest came from what was there. 90 TJS + 50 USD × 10.
        let result = book.result(in: month, now: date("2026-12-20"))
        #expect(result == PeriodResult(start: 590_00, income: 40_00, expense: 100_00, end: 530_00, isAhead: false))
        #expect(result.other == 0)
        #expect(book.result(in: month, now: date("2026-11-02")).isAhead)
        // All the time: from the opening balances to everything recorded.
        let all = book.result(in: .everything, now: date("2026-12-20"))
        #expect(all.start == 600_00)
        #expect(all.end == 525_00)
        #expect(all.other == 0)
        // Money moved to an account outside the totals is neither income nor spending.
        book.accounts[1].excludedFromStats = true
        book.records.append(Record(type: .transfer, amount: 20_00, accountID: cash, toAccountID: card, toAmount: 2_00, date: date("2026-11-04")))
        let moved = book.result(in: month, now: date("2026-12-20"))
        #expect(moved.other == -20_00)
        #expect(moved.start + moved.income - moved.expense + moved.other == moved.end)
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
        #expect(book.records(matching: RecordFilter(text: "7")).count == 1, "search by amount")
        #expect(book.records(matching: RecordFilter(text: "9,00")).count == 1)
        #expect(book.records(matching: RecordFilter(text: "8")).isEmpty)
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

struct CurrencyAndForecastTests {
    @Test func convertsThroughTheBaseCurrency() {
        var (book, _, _, _, _) = sample()
        book.currencies.append(Currency(code: "EUR", rate: 12))
        #expect(book.convert(10_00, from: "USD", to: "TJS") == 100_00)
        #expect(book.convert(100_00, from: "TJS", to: "USD") == 10_00)
        #expect(book.convert(10_00, from: "EUR", to: "USD") == 12_00)
        #expect(book.convert(5_55, from: "TJS", to: "TJS") == 5_55)
    }

    @Test func changingTheBaseCurrencyKeepsTheMoneyTheSame() {
        var (book, cash, card, _, _) = sample()
        book.currencies.append(Currency(code: "EUR", rate: 12))
        book.budgets = [Budget(name: "Еда", amount: 1000_00)]
        book.goals = [Goal(name: "Отпуск", target: 500_00, saved: 100_00)]
        let before = book.totalBalance()
        let changed = book.changeBaseCurrency(to: "USD")
        #expect(changed)
        #expect(book.baseCurrency == "USD")
        #expect(book.rate("USD") == 1)
        #expect(book.rate("TJS") == Decimal(1) / Decimal(10))
        #expect(book.rate("EUR") == Decimal(12) / Decimal(10))
        // 100 TJS + 50 USD = 600 TJS before, 60 USD after.
        let after: Minor = 60_00
        #expect(book.totalBalance() == after)
        #expect(Money.minor(Money.decimal(before) / 10) == after)
        let budget: Minor = 100_00, target: Minor = 50_00, saved: Minor = 10_00
        #expect(book.budgets[0].amount == budget)
        #expect(book.goals[0].target == target && book.goals[0].saved == saved)
        #expect(book.balance(of: cash) == 100_00 && book.balance(of: card) == 50_00, "accounts keep their own money")
        let unknown = book.changeBaseCurrency(to: "GBP")
        #expect(!unknown, "no rate, no change")
    }

    @Test func paidInAnotherCurrencyMovesTheAccountByTheConvertedAmount() {
        let (book, cash, card, food, _) = sample()
        let store = Store(fileURL: nil, book: book)
        // 20 USD paid from the TJS cash account: 200 TJS leave it.
        store.save(Record(type: .expense, amount: 200_00, accountID: cash, categoryID: food, date: .now,
                          originalAmount: 20_00, originalCurrency: "USD"))
        #expect(store.book.balance(of: cash) == 100_00 - 200_00)
        #expect(store.book.records[0].originalCurrency == "USD")
        // The account's own currency, or a transfer, keeps no original.
        store.save(Record(type: .expense, amount: 1_00, accountID: card, date: .now, originalAmount: 1_00, originalCurrency: "USD"))
        store.save(Record(type: .transfer, amount: 1_00, accountID: cash, toAccountID: card, date: .now, originalAmount: 9, originalCurrency: "USD"))
        #expect(store.book.records[1].originalAmount == nil)
        #expect(store.book.records[2].originalAmount == nil)
    }

    @Test func forecastIsBalancePlannedPaymentsAndSpendingPace() {
        var (book, cash, _, food, salary) = sample()
        book.accounts.removeLast() // only the cash account, 100 TJS to start
        // 90 days back: 10 out and 20 in every day without plans.
        let now = date("2026-11-16")
        for back in stride(from: 1, through: 90, by: 1) {
            let day = AppCalendar.current.date(byAdding: .day, value: -back, to: now)!
            book.records.append(Record(type: .expense, amount: 10_00, accountID: cash, categoryID: food, date: day))
            book.records.append(Record(type: .income, amount: 20_00, accountID: cash, categoryID: salary, date: day))
        }
        book.planned = [PlannedPayment(name: "Аренда", amount: 300_00, accountID: cash, categoryID: food, startDate: date("2026-11-25"))]
        let month = Period(mode: .month, anchor: now).range
        let forecast = book.forecast(to: month, now: now)
        let expectedNow: Minor = 1000_00 // 100 to start, +10 a day for 90 days
        #expect(forecast?.now == expectedNow)
        #expect(forecast?.planned == -300_00)
        #expect(forecast?.daysLeft == 15)
        // The pace is the spending of the last 30 days only (10 a day); money coming in is not counted on.
        #expect(forecast?.usual == -150_00)
        let expectedEnd: Minor = 550_00 // 1000 − 300 rent − 150 spending
        #expect(forecast?.end == expectedEnd)
        // No budgets and no debts: all the spending is outside budgets, so 550 is left and 20 % of it goes to goals.
        #expect(forecast?.budgets == 0)
        #expect(forecast?.plannedOutside == -300_00)
        #expect(forecast?.uncovered == -150_00)
        #expect(forecast?.remainder == 550_00)
        #expect(forecast?.savings == 110_00)
        // A past period has no forecast.
        #expect(book.forecast(to: Period(mode: .month, anchor: date("2026-10-10")).range, now: now) == nil)
    }
}

struct ReminderTests {
    @Test func paymentAndDebtReminders() {
        var (book, cash, _, food, _) = sample()
        let now = date("2026-11-08")
        var rent = PlannedPayment(name: "Аренда", amount: 2500_00, accountID: cash, categoryID: food, startDate: date("2026-11-10"))
        rent.remind = true
        var quiet = PlannedPayment(name: "Тихий", amount: 1, accountID: cash, startDate: date("2026-11-10"))
        quiet.remind = false
        book.planned = [rent, quiet]
        book.debts = [Debt(direction: .lent, person: "Фаррух", accountID: cash, amount: 500_00, date: date("2026-11-01"), dueDate: date("2026-11-20"))]
        let notices = Reminders.notices(for: book, now: now)
        // Rent on Nov 10 and Dec 10 (Jan 10 is past the 60 days): 2 occurrences × 2 reminders; the debt: 2.
        #expect(notices.filter { $0.id.hasPrefix("payment.\(rent.id)") }.count == 4)
        #expect(!notices.contains { $0.id.hasPrefix("payment.\(quiet.id)") })
        #expect(notices.filter { $0.id.hasPrefix("debt.") }.count == 2)
        let first = notices[0]
        #expect(first.title == "Завтра: Аренда")
        #expect(AppCalendar.current.component(.day, from: first.date) == 9)
        #expect(AppCalendar.current.component(.hour, from: first.date) == 9)
        #expect(notices == notices.sorted { $0.date < $1.date })
        #expect(Reminders.notices(for: book, payments: false, debts: false, now: now).isEmpty)
    }

    @Test func budgetAlertsFireOnceWhenCrossing() {
        var (book, cash, _, food, _) = sample()
        let now = date("2026-11-08")
        book.budgets = [Budget(name: "Еда", amount: 100_00, categoryIDs: [food], alertPercent: 80)]
        var after = book
        after.records.append(Record(type: .expense, amount: 85_00, accountID: cash, categoryID: food, date: date("2026-11-05")))
        let warn = Reminders.budgetAlerts(before: book, after: after, now: now)
        #expect(warn.count == 1 && warn[0].id.hasSuffix(".warn"))
        var over = after
        over.records.append(Record(type: .expense, amount: 20_00, accountID: cash, categoryID: food, date: date("2026-11-06")))
        let alerts = Reminders.budgetAlerts(before: after, after: over, now: now)
        #expect(alerts.count == 1 && alerts[0].id.hasSuffix(".over"))
        #expect(Reminders.budgetAlerts(before: over, after: over, now: now).isEmpty, "no repeat without a new crossing")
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
        let free: Minor = 265_00 // 300 − 10 spent − 25 planned, no guessing
        #expect(status.freeAfterPlanned == free)
        #expect(status.predicted == 80_00)
        #expect(status.expectedBalance == 220_00)
    }

    @Test func choosingSubcategoriesForABudget() {
        var (book, _, _, food, _) = sample()
        let market = book.categories[1].id
        let shop = Category(name: "Магазин", parentID: food, icon: "basket", color: 0)
        book.categories.append(shop)
        // Ticking the parent ticks only it: the whole category.
        var chosen = book.toggling(food, in: [])
        #expect(Set(chosen) == [food])
        // A subcategory then replaces the whole category.
        chosen = book.toggling(market, in: chosen)
        #expect(Set(chosen) == [market])
        // Unticking the last one brings the whole category back.
        chosen = book.toggling(market, in: chosen)
        #expect(Set(chosen) == [food])
        // All the subcategories one by one tick the parent too.
        chosen = book.toggling(shop.id, in: book.toggling(market, in: []))
        #expect(Set(chosen) == [food, market, shop.id])
        // The parent clears the whole family.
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
        // Full, but the money is still there: the goal is not finished yet.
        #expect(store.book.goals[0].state == .active)
        #expect(store.book.goals[0].isFull)
        store.addToGoal(goal.id, amount: -10_00)
        #expect(!store.book.goals[0].isFull)
        #expect(store.book.goals[0].saved == 90_00)
        // Taking everything out of a full goal finishes it.
        store.addToGoal(goal.id, amount: 10_00)
        store.completeGoal(goal.id)
        #expect(store.book.goals[0].state == .reached)
        #expect(store.book.goals[0].saved == 0)
        #expect(store.book.goals[0].deposits?.reduce(0) { $0 + $1.amount } == 0)
        // Repeating starts it over; money put into a finished goal does the same.
        store.repeatGoal(goal.id)
        #expect(store.book.goals[0].state == .active)
        store.completeGoal(goal.id)
        store.addToGoal(goal.id, amount: 5_00)
        #expect(store.book.goals[0].state == .active)
        #expect(store.book.goals[0].saved == 5_00)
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
    @Test func overviewSplitsIncomeDebtsLoansAndBudgetPerMonth() {
        var (book, cash, _, food, _) = sample()
        let debt = UUID(), loan = UUID()
        book.records = [
            Record(type: .income, amount: 1000_00, accountID: cash, date: date("2026-11-02")),
            Record(type: .expense, amount: 100_00, accountID: cash, categoryID: food, date: date("2026-11-03")),
            Record(type: .expense, amount: 300_00, accountID: cash, date: date("2026-11-04"), debtID: debt),
            Record(type: .income, amount: 50_00, accountID: cash, date: date("2026-11-05"), debtID: debt),
            Record(type: .expense, amount: 150_00, accountID: cash, date: date("2026-11-06"), loanID: loan),
        ]
        book.budgets = [Budget(name: "Еда", amount: 200_00)]
        let store = Store(fileURL: nil, book: book)
        let november = store.book.overview(year: 2026)[10]
        #expect(november.income == 1000_00)
        #expect(november.debts == 300_00)
        #expect(november.loans == 150_00)
        #expect(november.budget == 200_00)
        // Plain expenses are covered by the budget, not listed.
        #expect(november.free == 350_00)
    }

    @Test func aMonthWithoutIncomeHasNoFreeMoneyYet() {
        var (book, cash, _, _, _) = sample()
        book.budgets = [Budget(name: "Еда", amount: 200_00)]
        book.records = [Record(type: .income, amount: 500_00, accountID: cash, date: date("2026-11-02"))]
        let months = book.overview(year: 2026)
        #expect(months[10].free == 300_00)
        #expect(months[11].free == nil, "December: planned budget, no earnings: nothing to subtract from")
        #expect(months[11].budget == 200_00, "the budget itself is still shown")
    }

    @Test func erasingAMonthKeepsOtherMonthsAndAccounts() {
        var (book, cash, _, food, _) = sample()
        book.records = [
            Record(type: .expense, amount: 1_00, accountID: cash, categoryID: food, date: date("2026-11-02")),
            Record(type: .expense, amount: 1_00, accountID: cash, categoryID: food, date: date("2026-11-30")),
            Record(type: .expense, amount: 1_00, accountID: cash, categoryID: food, date: date("2026-10-31")),
        ]
        let store = Store(fileURL: nil, book: book)
        let removed = store.eraseRecords(inMonthOf: date("2026-11-15"))
        #expect(removed == 2)
        #expect(store.book.records.count == 1)
        #expect(store.book.accounts.count == book.accounts.count)
        store.eraseAll()
        #expect(!store.book.isSetUp)
        #expect(store.book.records.isEmpty)
    }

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
        // The card's own expense goes; the transfer to it stays on cash as an expense.
        #expect(store.book.records.map(\.type) == [.expense, .expense])
        #expect(store.book.records.allSatisfy { $0.accountID == cash })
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
        store.flush()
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

// MARK: - Loans

struct LoanTests {
    private func loan(_ cash: UUID, scheme: LoanScheme = .annuity, first: String = "2026-12-10") -> Loan {
        Loan(name: "Автокредит", principal: 30_000_00, annualRate: 18, termMonths: 24, scheme: scheme,
             start: date("2026-11-10"), firstPayment: date(first), accountID: cash)
    }

    @Test func annuityPaymentAndScheduleCloseTheDebt() {
        let (book, cash, _, _, _) = sample()
        let schedule = LoanMath.schedule(principal: 30_000_00, annualRate: 18, termMonths: 24, scheme: .annuity, firstPayment: date("2026-12-10"))
        _ = book
        #expect(schedule.count == 24)
        #expect(schedule[0].payment == 1_497_72)
        #expect(schedule[0].interest == 450_00) // 30 000 × 1.5 %
        #expect(schedule.last?.balanceAfter == 0)
        #expect(schedule.map(\.principal).reduce(0, +) == 30_000_00)
        _ = cash
    }

    @Test func differentiatedPaymentsFall() {
        let schedule = LoanMath.schedule(principal: 12_000_00, annualRate: 12, termMonths: 12, scheme: .differentiated, firstPayment: date("2026-12-10"))
        #expect(schedule[0].principal == 1_000_00)
        #expect(schedule[0].interest == 120_00)
        #expect(schedule[1].payment < schedule[0].payment)
        #expect(schedule.last?.balanceAfter == 0)
    }

    @Test func ownPaymentShortensTheTerm() {
        let own = LoanMath.schedule(principal: 30_000_00, annualRate: 18, termMonths: 24, scheme: .annuity,
                                    firstPayment: date("2026-12-10"), fixedPayment: 1_600_00)
        #expect(own.count < 24)
        #expect(own[0].payment == 1_600_00)
        #expect(own.last?.balanceAfter == 0)
    }

    @Test func summaryAfterPaymentsAndAnExtraPayment() {
        let (book, cash, _, _, _) = sample()
        var item = loan(cash)
        item.handled = 2
        var withLoan = book
        withLoan.loans = [item]
        let summary = withLoan.summary(of: item)
        #expect(summary.remaining == 27_888_84)
        #expect(summary.paymentsLeft == 22)
        item.extras = [LoanExtraPayment(date: date("2026-12-20"), amount: 5_000_00)]
        withLoan.loans = [item]
        let after = withLoan.summary(of: item)
        #expect(after.remaining < summary.remaining - 4_000_00)
    }

    @Test func payingAnInstallmentRecordsItAndMovesOn() {
        let (book, cash, _, _, _) = sample()
        let item = loan(cash, first: "2026-11-10")
        var withLoan = book
        withLoan.loans = [item]
        let store = Store(fileURL: nil, book: withLoan)
        store.payNextInstallment(of: item.id)
        #expect(store.book.loan(item.id)?.handled == 1)
        let record = store.book.records.first { $0.loanID == item.id }
        #expect(record?.amount == 1_497_72)
        #expect(record?.accountID == cash)
        #expect(store.book.balance(of: cash) == 100_00 - 1_497_72)
    }

    @Test func autoPayRecordsDueInstallmentsOnce() {
        let (book, cash, _, _, _) = sample()
        var item = loan(cash, first: "2026-09-10")
        item.autoPay = true
        var withLoan = book
        withLoan.loans = [item]
        let now = date("2026-11-11")
        #expect(withLoan.runLoanAutoPay(now: now) == 3) // 10 Sep, 10 Oct, 10 Nov
        #expect(withLoan.runLoanAutoPay(now: now) == 0)
        #expect(withLoan.records.filter { $0.loanID == item.id }.count == 3)
    }

    @Test func loanRemindersFollowTheSwitch() {
        let (book, cash, _, _, _) = sample()
        var item = loan(cash)
        var withLoan = book
        item.remind = false
        withLoan.loans = [item]
        #expect(Reminders.notices(for: withLoan, now: date("2026-11-11")).isEmpty)
        item.remind = true
        withLoan.loans = [item]
        let notices = Reminders.notices(for: withLoan, now: date("2026-11-11"))
        // The 60-day horizon holds 10 Dec and 10 Jan, each with a day-before and an on-the-day reminder.
        #expect(notices.count == 4)
        #expect(notices.allSatisfy { $0.target == .loan(item.id) })
    }

    @Test func overviewListRunsPastDecemberWhileALoanIsPaid() {
        let (book, cash, _, _, _) = sample()
        var withLoan = book
        withLoan.loans = [loan(cash)] // last payment in November 2028
        let now = date("2026-11-11")
        let months = withLoan.overview(year: 2026, now: now)
        #expect(months.count == 35)
        #expect(months[11].loans == 1_497_72 && months[12].loans == 1_497_72)
        #expect(months.last.map { AppCalendar.current.component(.year, from: $0.start) } == 2028)
        #expect(withLoan.overview(year: 2025, now: now).count == 12, "past years keep twelve months")
    }

    @Test func overviewShowsYearsOneAtATimeAndKnowsWhenThereIsMore() {
        let (book, cash, _, _, _) = sample()
        var withLoan = book
        withLoan.loans = [loan(cash)] // payments until November 2028
        let now = date("2026-11-11")
        #expect(withLoan.overview(year: 2026, now: now, extend: false).count == 12)
        #expect(withLoan.hasOverviewData(year: 2027, now: now))
        #expect(withLoan.hasOverviewData(year: 2028, now: now))
        #expect(!withLoan.hasOverviewData(year: 2029, now: now), "nothing left to show")
        // Budgets alone are not data.
        var onlyBudget = book
        onlyBudget.budgets = [Budget(name: "Еда", amount: 100_00)]
        #expect(!onlyBudget.hasOverviewData(year: 2027, now: now))
    }
}

// MARK: - Reminders: options, targets, inbox

struct ReminderOptionTests {
    private func settings(_ saved: [String: Bool] = [:], isSetUp: Bool) -> (ReminderSettings, UserDefaults) {
        let name = "HamyonReminderTests.\(UUID())"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        for (key, value) in saved { defaults.set(value, forKey: key) }
        let settings = ReminderSettings(defaults: defaults)
        settings.settle(isSetUp: isSetUp)
        return (settings, defaults)
    }

    @Test func aNewUserHasRemindersOffAndIsAsked() {
        let (fresh, defaults) = settings(isSetUp: false)
        #expect([fresh.payments, fresh.debts, fresh.budgets, fresh.loans, fresh.offered] == [false, false, false, false, false])
        // Closed on the offer, with the currency already chosen: asked again, still off.
        let again = ReminderSettings(defaults: defaults)
        again.settle(isSetUp: true)
        #expect([again.payments, again.loans, again.offered] == [false, false, false])
        again.offered = true
        #expect(ReminderSettings(defaults: defaults).offered)
    }

    @Test func anOldUserKeepsTheRemindersAndIsNotAsked() {
        let (untouched, defaults) = settings(isSetUp: true)
        #expect([untouched.payments, untouched.debts, untouched.budgets, untouched.loans, untouched.offered] == [true, false, false, true, true])
        #expect(ReminderSettings(defaults: defaults).payments, "on after the next launch too")
        let (chosen, _) = settings(["HamyonRemindPayments": false, "HamyonRemindBudgets": true], isSetUp: true)
        #expect([chosen.payments, chosen.budgets, chosen.loans] == [false, true, true])
    }

    @Test func newPaymentsAndLoansDoNotRemindByDefault() {
        let (_, cash, _, _, _) = sample()
        #expect(PlannedPayment(name: "A", amount: 1, accountID: cash, startDate: date("2026-11-10")).remind == false)
        #expect(Loan(name: "L", principal: 1, annualRate: 0, termMonths: 1, start: date("2026-11-10"), firstPayment: date("2026-11-10"), accountID: cash).remind == false)
    }

    @Test func onlyTheChosenRemindersAtTheChosenTime() {
        var (book, cash, _, _, _) = sample()
        var payment = PlannedPayment(name: "Связь", amount: 75_00, accountID: cash, startDate: date("2026-11-20"))
        payment.remind = true
        payment.remindDayBefore = false
        payment.remindMinutes = 8 * 60 + 30
        payment.repeatUnit = .none
        book.planned = [payment]
        let notices = Reminders.notices(for: book, now: date("2026-11-11"))
        #expect(notices.count == 1)
        #expect(notices[0].id.hasSuffix(".day"))
        let calendar = AppCalendar.current
        #expect(calendar.component(.hour, from: notices[0].date) == 8)
        #expect(calendar.component(.minute, from: notices[0].date) == 30)
        #expect(notices[0].target == .payment(payment.id))
    }

    @Test func targetsSurviveTheirKeyAndTheirJSON() throws {
        let id = UUID()
        for target in [NoticeTarget.payment(id), .loan(id), .debt(id), .budget(id)] {
            #expect(NoticeTarget(key: target.key) == target)
            let data = try JSONEncoder().encode(target)
            #expect(try JSONDecoder().decode(NoticeTarget.self, from: data) == target)
        }
        #expect(NoticeTarget(key: "nonsense") == nil)
    }
}

struct NoticeInboxTests {
    private func book(remindFrom day: String = "2026-11-10") -> (Book, PlannedPayment) {
        var (book, cash, _, food, _) = sample()
        var rent = PlannedPayment(name: "Аренда", amount: 2500_00, accountID: cash, categoryID: food, startDate: date(day))
        rent.remind = true
        rent.repeatUnit = .none
        book.planned = [rent]
        return (book, rent)
    }

    @Test func remindersArriveOnlyWhenTheirTimeComes() {
        let (book, _) = book()
        let inbox = NoticeInbox(persists: false)
        inbox.sync(book, now: date("2026-11-08"), payments: true, debts: false, loans: false)
        #expect(inbox.list.isEmpty, "nothing has arrived yet")
        inbox.sync(book, now: date("2026-11-09"), payments: true, debts: false, loans: false)
        #expect(inbox.list.map(\.title) == ["Завтра: Аренда"])
        inbox.sync(book, now: date("2026-11-10"), payments: true, debts: false, loans: false)
        #expect(inbox.list.map(\.title) == ["Сегодня: Аренда", "Завтра: Аренда"])
    }

    @Test func aSwipedReminderDoesNotComeBack() {
        let (book, _) = book()
        let inbox = NoticeInbox(persists: false)
        inbox.sync(book, now: date("2026-11-08"), payments: true, debts: false, loans: false)
        inbox.sync(book, now: date("2026-11-09"), payments: true, debts: false, loans: false)
        inbox.dismiss(inbox.list[0].id)
        inbox.sync(book, now: date("2026-11-09"), payments: true, debts: false, loans: false)
        inbox.sync(book, now: date("2026-11-10"), payments: true, debts: false, loans: false)
        #expect(inbox.list.map(\.title) == ["Сегодня: Аренда"])
    }

    @Test func dealingWithAPaymentClearsItsReminders() {
        let (book, rent) = book()
        let inbox = NoticeInbox(persists: false)
        inbox.sync(book, now: date("2026-11-08"), payments: true, debts: false, loans: false)
        inbox.sync(book, now: date("2026-11-10"), payments: true, debts: false, loans: false)
        #expect(inbox.list.count == 2)
        inbox.dismiss(target: .payment(rent.id))
        #expect(inbox.list.isEmpty)
    }

    @Test func aResetClearsTheNotificationsList() {
        var (book, cash, _, _, _) = sample()
        var rent = PlannedPayment(name: "Аренда", amount: 100_00, accountID: cash, startDate: date("2026-11-10"))
        rent.remind = true
        rent.repeatUnit = .none
        let budget = Budget(name: "Еда", amount: 100_00)
        book.planned = [rent]
        book.budgets = [budget]
        let inbox = NoticeInbox(persists: false)
        inbox.sync(book, now: date("2026-11-08"), payments: true, debts: false, loans: false)
        inbox.add([Notice(id: "budget.x.over", target: .budget(budget.id), date: date("2026-11-09"), title: "Бюджет", body: "")])
        inbox.sync(book, now: date("2026-11-10"), payments: true, debts: false, loans: false)
        #expect(inbox.list.count == 3)
        // Only the payment is deleted: the alert of the budget stays.
        book.planned = []
        inbox.sync(book, now: date("2026-11-10"), payments: true, debts: false, loans: false)
        #expect(inbox.list.map(\.target) == [.budget(budget.id)])
        inbox.sync(Book(), now: date("2026-11-10"), payments: true, debts: false, loans: false)
        #expect(inbox.list.isEmpty)
    }

    @Test func budgetAlertsAndOldRemindersAreHandled() {
        let (book, _) = book()
        let inbox = NoticeInbox(persists: false)
        let alert = Notice(id: "budget.x.warn", target: .budget(UUID()), date: date("2026-11-09"), title: "Бюджет", body: "")
        inbox.add([alert, alert])
        #expect(inbox.list.count == 1, "the same alert is not added twice")
        inbox.sync(book, now: date("2026-12-20"), payments: true, debts: false, loans: false)
        #expect(inbox.list.isEmpty, "alerts older than 30 days are dropped")
    }
}

// MARK: - Undo, categories, budgets in the overview

struct UndoAndCategoryTests {
    @Test func undoTakesBackARecordedPayment() {
        var (book, cash, _, food, _) = sample()
        let payment = PlannedPayment(name: "Связь", amount: 75_00, accountID: cash, categoryID: food, startDate: date("2026-11-10"))
        book.planned = [payment]
        book.confirm(payment.id)
        #expect(book.records.count == 1)
        #expect(book.lastHandled(of: book.planned[0])?.record != nil)
        book.undoLast(payment.id)
        #expect(book.records.isEmpty)
        #expect(book.planned[0].handled == 0)
        #expect(book.lastHandled(of: book.planned[0]) == nil)
        #expect(book.balance(of: cash) == 100_00)
    }

    @Test func undoTakesBackASkipAndStepsBackSeveralTimes() {
        var (book, cash, _, food, _) = sample()
        let payment = PlannedPayment(name: "Связь", amount: 75_00, accountID: cash, categoryID: food, startDate: date("2026-11-10"))
        book.planned = [payment]
        book.skip(payment.id)
        book.confirm(payment.id)
        #expect(book.planned[0].handled == 2)
        book.undoLast(payment.id) // the December record
        #expect(book.records.isEmpty == true)
        #expect(book.lastHandled(of: book.planned[0])?.record == nil, "the November one was skipped")
        book.undoLast(payment.id)
        #expect(book.planned[0].handled == 0)
        book.undoLast(payment.id) // nothing left: stays at zero
        #expect(book.planned[0].handled == 0)
    }

    @Test func severalCategoriesCanBeTickedForABudget() {
        var (book, _, _, food, _) = sample()
        let rest = Category(name: "Отдых", icon: "gamecontroller", color: 0)
        let cinema = Category(name: "Кино", parentID: rest.id, icon: "film", color: 0)
        book.categories += [rest, cinema]
        var chosen = book.toggling(food, in: [])
        chosen = book.toggling(rest.id, in: chosen)
        #expect(Set(chosen) == [food, rest.id], "both categories stay ticked")
        chosen = book.toggling(rest.id, in: chosen)
        #expect(Set(chosen) == [food], "one category off, the other stays")
    }

    @Test func confirmingAPaymentEarlyRecordsItToday() {
        var (book, cash, _, food, _) = sample()
        let tomorrow = date("2026-11-14")
        book.planned = [PlannedPayment(name: "Аренда", amount: 50_00, accountID: cash, categoryID: food, startDate: tomorrow)]
        let now = date("2026-11-13")
        book.confirm(book.planned[0].id, now: now)
        #expect(book.records.count == 1)
        #expect(book.records[0].date == now, "dated today, not tomorrow")
        #expect(book.planned[0].handled == 1)
        // Undo still finds the record by the occurrence, not by the date it was given.
        book.undoLast(book.planned[0].id)
        #expect(book.records.isEmpty)
    }

    @Test func budgetsCountPerMonthByTheirPeriod() {
        var (book, _, _, _, _) = sample()
        book.budgets = [
            Budget(name: "Месяц", amount: 300_00),
            Budget(name: "Год", amount: 1200_00, period: .year),
            Budget(name: "Неделя", amount: 70_00, period: .week),
            Budget(name: "Отпуск", amount: 100_00, period: .once, start: date("2026-11-21"), end: date("2026-12-10")),
        ]
        let november = book.overview(year: 2026)[10]
        // 300 + 1200/12 + 70 × 30/7 = 700, plus roughly half of the 100 for the trip (10 of its 19 days fall in November).
        #expect(november.budget >= 700_00 + 45_00)
        #expect(november.budget <= 700_00 + 55_00)
    }

    @Test func eraseAllLeavesAFreshBook() {
        let (book, _, _, _, _) = sample()
        let store = Store(fileURL: nil, book: book)
        store.eraseAll()
        #expect(store.book.isSetUp == false)
    }
}

struct ThemeTests {
    @Test func blackIsADarkSchemeWithItsOwnName() {
        #expect(AppearanceMode.allCases.map(\.rawValue) == ["system", "light", "dark", "black"])
        #expect(AppearanceMode.black.scheme == .dark)
        #expect(AppearanceMode.system.scheme == nil)
        #expect(AppearanceMode(rawValue: "black")?.title == "Чёрный")
    }
}

// MARK: - Photos

import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

struct PhotoTests {
    init() {
        PhotoStore.directory = FileManager.default.temporaryDirectory.appendingPathComponent("HamyonPhotoTests", isDirectory: true)
        try? FileManager.default.createDirectory(at: PhotoStore.directory, withIntermediateDirectories: true)
    }

    /// A plain picture of the given size as PNG data.
    private func picture(_ width: Int, _ height: Int) -> Data {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    @Test func savedPicturesAreScaledDownJPEGs() throws {
        let name = try #require(PhotoStore.save(picture(3200, 2400)))
        defer { PhotoStore.delete([name]) }
        #expect(name.hasSuffix(".jpg"))
        let image = try #require(PhotoStore.image(named: name, maxPixel: 4000))
        #expect(max(image.width, image.height) <= PhotoStore.maxPixel)
        #expect(image.width > image.height, "the proportions stay")
        #expect(PhotoStore.save(Data("not a picture".utf8)) == nil)
    }

    private func bookWithPhotos() -> (Store, UUID, [String]) {
        var (book, cash, _, food, _) = sample()
        let names = (0..<2).compactMap { _ in PhotoStore.save(picture(400, 300)) }
        var record = Record(type: .expense, amount: 10_00, accountID: cash, categoryID: food, date: date("2026-11-03"))
        record.photos = names
        book.records = [record]
        return (Store(fileURL: nil, book: book), record.id, names)
    }

    @Test func deletingARecordRemovesItsFiles() {
        let (store, id, names) = bookWithPhotos()
        #expect(names.count == 2 && names.allSatisfy(PhotoStore.exists))
        store.delete(record: id)
        #expect(names.allSatisfy { !PhotoStore.exists($0) })
    }

    @Test func aCopyOfARecordGetsFilesOfItsOwn() throws {
        let (store, id, names) = bookWithPhotos()
        defer { store.eraseAll() }
        let copy = try #require(store.duplicate(record: id))
        #expect(copy.photoNames.count == 2)
        #expect(Set(copy.photoNames).isDisjoint(with: names))
        store.delete(record: id)
        #expect(copy.photoNames.allSatisfy(PhotoStore.exists), "the copy keeps its photos")
    }

    @Test func erasingRemovesPhotosOfTheErasedMonthOnly() {
        var (store, id, names) = bookWithPhotos()
        let other = PhotoStore.save(picture(300, 300))!
        var later = store.book.records[0]
        later.id = UUID()
        later.date = date("2026-12-03")
        later.photos = [other]
        store.save(later)
        #expect(store.eraseRecords(inMonthOf: date("2026-11-15")) == 1)
        #expect(names.allSatisfy { !PhotoStore.exists($0) })
        #expect(PhotoStore.exists(other))
        store.eraseAll()
        #expect(!PhotoStore.exists(other))
        _ = id
        names = []
    }

    @Test func sweepKeepsUsedAndYoungFiles() throws {
        let used = try #require(PhotoStore.save(picture(200, 200)))
        let young = try #require(PhotoStore.save(picture(200, 200)))
        let old = try #require(PhotoStore.save(picture(200, 200)))
        defer { PhotoStore.delete([used, young, old]) }
        let past = Date.now.addingTimeInterval(-3 * 86_400)
        for name in [used, old] { try FileManager.default.setAttributes([.modificationDate: past], ofItemAtPath: PhotoStore.url(for: name).path) }
        PhotoStore.sweep(keeping: [used])
        #expect(PhotoStore.exists(used))
        #expect(PhotoStore.exists(young), "a form may still be open")
        #expect(!PhotoStore.exists(old))
    }

    @Test func oldFilesWithoutPhotosStillDecode() throws {
        let record = Record(type: .expense, amount: 5, accountID: UUID(), date: date("2026-11-03"))
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as! [String: Any]
        json.removeValue(forKey: "photos")
        let decoded = try JSONDecoder().decode(Record.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.photoNames.isEmpty)
    }
}

@Suite struct AuditFixTests {
    @Test func plannedTransferBetweenCurrenciesArrivesConverted() {
        let (book, cash, card, _, _) = sample()
        let store = Store(fileURL: nil, book: book)
        let payment = PlannedPayment(name: "С карты", type: .transfer, amount: 5_00, accountID: card, toAccountID: cash,
                                     startDate: date("2026-11-01"))
        store.save(payment)
        store.confirm(planned: payment.id)
        // 5 $ at 10 смн each.
        #expect(store.book.records.last?.toAmount == 50_00)
        #expect(store.book.balance(of: cash) == 150_00)
        #expect(store.book.balance(of: card) == 45_00)
    }

    @Test func plannedTransferInOneCurrencyKeepsItsAmount() {
        var (book, cash, _, _, _) = sample()
        let wallet = Account(name: "Копилка", currency: "TJS")
        book.accounts.append(wallet)
        let store = Store(fileURL: nil, book: book)
        let payment = PlannedPayment(name: "В копилку", type: .transfer, amount: 20_00, accountID: cash, toAccountID: wallet.id,
                                     startDate: date("2026-11-01"))
        store.save(payment)
        store.confirm(planned: payment.id)
        #expect(store.book.records.last?.toAmount == nil)
        #expect(store.book.balance(of: wallet.id) == 20_00)
    }

    @Test func debtRepaidThroughAnotherCurrencyIsConverted() {
        let (book, cash, card, _, _) = sample()
        let store = Store(fileURL: nil, book: book)
        let debt = Debt(direction: .lent, person: "Фаррух", accountID: card, amount: 20_00, date: date("2026-11-01"))
        store.save(debt)
        // 100 смн is 10 $: half of the debt.
        store.addRepayment(to: debt.id, amount: 100_00, accountID: cash, date: date("2026-11-05"))
        #expect(store.book.remaining(store.book.debts[0]) == 10_00)
        #expect(store.book.debts[0].state == .active)
        store.addRepayment(to: debt.id, amount: 100_00, accountID: cash, date: date("2026-11-06"))
        #expect(store.book.remaining(store.book.debts[0]) == 0)
        #expect(store.book.debts[0].state == .closed)
    }

    @Test func movingAPaymentKeepsWhatWasAlreadyHandled() {
        let (book, cash, _, food, _) = sample()
        let store = Store(fileURL: nil, book: book)
        var payment = PlannedPayment(name: "Аренда", amount: 10_00, accountID: cash, categoryID: food, startDate: date("2026-01-10"))
        store.save(payment)
        for _ in 0..<3 { store.confirm(planned: payment.id) }
        payment = store.book.planned[0]
        payment.startDate = date("2026-01-15")
        store.save(payment)
        // January to March stay paid; the next one is in April on the new day.
        #expect(store.book.planned[0].handled == 3)
        #expect(store.book.nextDate(of: store.book.planned[0]) == date("2026-04-15"))
        #expect(store.book.records.count == 3)
    }

    @Test func autoPaymentDoesNotRepeatAfterItsRhythmChanges() {
        let (book, cash, _, food, _) = sample()
        let store = Store(fileURL: nil, book: book)
        var payment = PlannedPayment(name: "Интернет", amount: 10_00, accountID: cash, categoryID: food, startDate: date("2026-01-10"), autoConfirm: true)
        store.save(payment)
        store.runDuePayments(now: date("2026-03-20"))
        #expect(store.book.records.count == 3)
        payment = store.book.planned[0]
        payment.repeatEvery = 2
        store.save(payment)
        store.runDuePayments(now: date("2026-03-20"))
        #expect(store.book.records.count == 3)
    }

    @Test func aPaymentNeverHandledFollowsItsNewStart() {
        let (book, cash, _, food, _) = sample()
        let store = Store(fileURL: nil, book: book)
        var payment = PlannedPayment(name: "Спорт", amount: 10_00, accountID: cash, categoryID: food, startDate: date("2026-01-10"))
        store.save(payment)
        payment.startDate = date("2026-02-01")
        store.save(payment)
        #expect(store.book.planned[0].handled == 0)
        #expect(store.book.nextDate(of: store.book.planned[0]) == date("2026-02-01"))
    }
}

@Suite struct SafetyTests {
    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("HamyonSafety-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func aFileFromANewerVersionIsLeftAlone() throws {
        let file = try folder().appendingPathComponent("hamyon.json")
        var (book, _, _, _, _) = sample()
        book.version = Book.currentVersion + 1
        let saved = try Store.encode(book)
        try saved.write(to: file)

        let store = Store(fileURL: file)
        #expect(store.blockedReason != nil)
        #expect(!store.book.isSetUp)
        // Nothing the app does now reaches the file.
        store.setUp(base: "USD")
        #expect(try Data(contentsOf: file) == saved)
        #expect(throws: Store.StoreError.self) { try Store.decode(saved) }
    }

    @Test func aBrokenFileIsSetAsideNotOverwritten() throws {
        let directory = try folder()
        let file = directory.appendingPathComponent("hamyon.json")
        try Data("{ not json".utf8).write(to: file)
        let store = Store(fileURL: file)
        #expect(store.blockedReason == nil)
        #expect(store.loadProblem != nil)
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(names.contains { $0.hasPrefix("hamyon.corrupt-") })
    }

    @Test func launchKeepsOneCopyADay() throws {
        let file = try folder().appendingPathComponent("hamyon.json")
        let (book, _, _, _, _) = sample()
        try Store.encode(book).write(to: file)
        let first = Store(fileURL: file)
        #expect(first.snapshots().count == 1)
        let second = Store(fileURL: file)
        #expect(second.snapshots().count == 1)
    }

    @Test func eraseAndRestoreLeaveACopyToComeBackTo() throws {
        let file = try folder().appendingPathComponent("hamyon.json")
        let (book, cash, _, food, _) = sample()
        try Store.encode(book).write(to: file)
        let store = Store(fileURL: file)
        store.save(Record(type: .expense, amount: 7_00, accountID: cash, categoryID: food, date: date("2026-11-10")))
        store.eraseAll()
        #expect(!store.book.isSetUp)
        // The newest copy is the one taken right before the erase: it has the record.
        let newest = try #require(store.snapshots().first)
        try store.restore(from: Data(contentsOf: newest.url))
        #expect(store.book.records.count == 1)
        #expect(store.book.balance(of: cash) == 93_00)
    }

    @Test func oldCopiesAreDropped() throws {
        let file = try folder().appendingPathComponent("hamyon.json")
        let (book, _, _, _, _) = sample()
        try Store.encode(book).write(to: file)
        let store = Store(fileURL: file)
        for day in 0..<(Store.snapshotLimit + 5) {
            store.makeSnapshot(daily: true, now: date("2026-01-01").addingTimeInterval(Double(day) * 86_400))
        }
        #expect(store.snapshots().count == Store.snapshotLimit)
    }
}

@Suite struct SyncPrepTests {
    @Test func onlyWhatChangedGetsANewTime() {
        let (book, cash, _, food, _) = sample()
        let store = Store(fileURL: nil, book: book)
        let first = Record(type: .expense, amount: 5_00, accountID: cash, categoryID: food, date: date("2026-11-01"))
        let second = Record(type: .expense, amount: 7_00, accountID: cash, categoryID: food, date: date("2026-11-02"))
        store.save(first)
        store.save(second)
        #expect(store.book.records.allSatisfy { $0.modified != nil })
        // Nothing touched the accounts or the categories.
        #expect(store.book.accounts.allSatisfy { $0.modified == nil })
        #expect(store.book.categories.allSatisfy { $0.modified == nil })

        var book2 = store.book
        book2.records[1].modified = date("2020-01-01")
        let again = Store(fileURL: nil, book: book2)
        var edited = again.book.records[0]
        edited.amount = 6_00
        again.save(edited)
        #expect(again.book.records[1].modified == date("2020-01-01"))
        #expect(again.book.records[0].modified! > date("2026-01-01"))
    }

    @Test func aDeletionLeavesATraceUntilTheThingComesBack() {
        let (book, cash, _, food, _) = sample()
        let store = Store(fileURL: nil, book: book)
        let record = Record(type: .expense, amount: 5_00, accountID: cash, categoryID: food, date: date("2026-11-01"))
        store.save(record)
        #expect(store.book.deleted == nil)
        store.delete(record: record.id)
        #expect(store.book.deleted?.contains { $0.kind == "record" && $0.id == record.id.uuidString } == true)
        store.save(record)
        #expect(store.book.deleted == nil)
    }

    @Test func deletingAnAccountTracesEverythingThatWentWithIt() {
        let (book, cash, card, food, _) = sample()
        let store = Store(fileURL: nil, book: book)
        store.save(Record(type: .expense, amount: 5_00, accountID: card, categoryID: food, date: date("2026-11-01")))
        store.delete(account: card)
        let kinds = Set((store.book.deleted ?? []).map(\.kind))
        #expect(kinds == ["account", "record"])
        #expect(store.book.account(cash) != nil)
    }

    @Test func aFullWipeLeavesOneMarkThatSurvivesSetup() {
        let (book, cash, _, food, _) = sample()
        let store = Store(fileURL: nil, book: book)
        store.save(Record(type: .expense, amount: 5_00, accountID: cash, categoryID: food, date: date("2026-11-01")))
        store.eraseAll()
        #expect(store.book.deleted?.map(\.kind) == ["everything"])
        store.setUp(base: "TJS")
        #expect(store.book.deleted?.contains { $0.kind == "everything" } == true)
        #expect(store.book.isSetUp)
    }

    @Test func theSameOccurrenceOnTwoDevicesIsOneRecord() {
        let (book, cash, _, food, _) = sample()
        var shared = book
        shared.planned = [PlannedPayment(name: "Аренда", amount: 10_00, accountID: cash, categoryID: food, startDate: date("2026-01-10"))]
        let phone = Store(fileURL: nil, book: shared), mac = Store(fileURL: nil, book: shared)
        phone.confirm(planned: shared.planned[0].id)
        mac.confirm(planned: shared.planned[0].id)
        #expect(phone.book.records[0].id == mac.book.records[0].id)
        // The next occurrence is another record.
        phone.confirm(planned: shared.planned[0].id)
        #expect(Set(phone.book.records.map(\.id)).count == 2)
    }

    @Test func undoFindsTheRecordEvenAfterItsDateWasEdited() {
        let (book, cash, _, food, _) = sample()
        let store = Store(fileURL: nil, book: book)
        let payment = PlannedPayment(name: "Аренда", amount: 10_00, accountID: cash, categoryID: food, startDate: date("2026-01-10"))
        store.save(payment)
        store.confirm(planned: payment.id)
        var record = store.book.records[0]
        record.date = date("2026-01-12")
        store.save(record)
        store.undoLast(planned: payment.id)
        #expect(store.book.records.isEmpty)
        #expect(store.book.planned[0].handled == 0)
        // Recorded again after the undo: the same identifier is free again.
        store.confirm(planned: payment.id)
        #expect(store.book.records.count == 1)
    }

    @Test func theSameLoanPaymentOnTwoDevicesIsOneRecord() {
        let (book, cash, _, _, _) = sample()
        var shared = book
        shared.loans = [Loan(name: "Кредит", principal: 1200_00, annualRate: 12, termMonths: 12,
                             start: date("2026-01-01"), firstPayment: date("2026-02-01"), accountID: cash)]
        let phone = Store(fileURL: nil, book: shared), mac = Store(fileURL: nil, book: shared)
        phone.payNextInstallment(of: shared.loans![0].id)
        mac.payNextInstallment(of: shared.loans![0].id)
        #expect(phone.book.records[0].id == mac.book.records[0].id)
        phone.payNextInstallment(of: shared.loans![0].id)
        #expect(Set(phone.book.records.map(\.id)).count == 2)
    }

    @Test func goalMoneyIsAListOfDeposits() {
        let (book, _, _, _, _) = sample()
        let store = Store(fileURL: nil, book: book)
        var goal = Goal(name: "Ноутбук", target: 100_00)
        store.save(goal)
        #expect(store.book.goals[0].deposits == nil)
        store.addToGoal(goal.id, amount: 30_00)
        store.addToGoal(goal.id, amount: -10_00)
        #expect(store.book.goals[0].deposits?.map(\.amount) == [30_00, -10_00])
        // Taking back more than there is stops at zero, and the list agrees.
        store.addToGoal(goal.id, amount: -50_00)
        #expect(store.book.goals[0].saved == 0)
        #expect(store.book.goals[0].deposits?.reduce(0) { $0 + $1.amount } == 0)
        // An amount typed into the form is a deposit for the difference.
        goal = store.book.goals[0]
        goal.saved = 40_00
        store.save(goal)
        #expect(store.book.goals[0].deposits?.last?.amount == 40_00)
    }

    @Test func anOlderGoalBecomesOneDepositWithAFixedIdentifier() throws {
        var (book, _, _, _, _) = sample()
        book.version = 1
        book.goals = [Goal(name: "Отпуск", target: 500_00, saved: 120_00)]
        let data = try Store.encode(book)
        let first = try Store.decode(data), second = try Store.decode(data)
        #expect(first.goals[0].deposits?.map(\.amount) == [120_00])
        #expect(first.goals[0].deposits?.first?.id == second.goals[0].deposits?.first?.id)
        #expect(first.version == Book.currentVersion)
    }

    @Test func startingCategoriesAreTheSameOnEveryDevice() {
        let phone = DefaultData.book(base: "TJS"), mac = DefaultData.book(base: "USD")
        #expect(phone.categories.map(\.id) == mac.categories.map(\.id))
        #expect(Set(phone.categories.map(\.id)).count == phone.categories.count)
        #expect(phone.debtsCategoryID(.expense) != nil)
        #expect(phone.debtsCategoryID(.expense) != phone.debtsCategoryID(.income))
    }

    @Test func anOlderBookMovesItsUntouchedCategoriesToTheSharedIdentifiers() throws {
        var book = Book()
        book.version = 1
        book.isSetUp = true
        let cash = Account(name: "Наличные", currency: "TJS")
        book.accounts = [cash]
        let food = Category(name: "Продукты", icon: "cart", color: 0)
        let market = Category(name: "Рынок", parentID: food.id, icon: "carrot", color: 0)
        let renamed = Category(name: "Мой транспорт", icon: "bus", color: 3)
        let own = Category(name: "Рынок", parentID: renamed.id, icon: "carrot", color: 3)
        book.categories = [food, market, renamed, own]
        book.records = [Record(type: .expense, amount: 5_00, accountID: cash.id, categoryID: market.id, date: date("2026-11-01")),
                        Record(type: .expense, amount: 6_00, accountID: cash.id, categoryID: own.id, date: date("2026-11-02"))]
        book.budgets = [Budget(name: "Еда", amount: 100_00, categoryIDs: [food.id])]
        book.planned = [PlannedPayment(name: "Базар", amount: 10_00, accountID: cash.id, categoryID: market.id, startDate: date("2026-11-01"))]

        let loaded = try Store.decode(Store.encode(book))
        let foodID = DefaultData.categoryID("Продукты", kind: .expense)
        let marketID = DefaultData.categoryID("Рынок", kind: .expense, parent: "Продукты")
        #expect(loaded.categories.map(\.id) == [foodID, marketID, renamed.id, own.id])
        #expect(loaded.categories[1].parentID == foodID)
        #expect(loaded.records.map(\.categoryID) == [marketID, own.id])
        #expect(loaded.budgets[0].categoryIDs == [foodID])
        #expect(loaded.planned[0].categoryID == marketID)
        // A second pass changes nothing.
        #expect(try Store.decode(Store.encode(loaded)) == loaded)
    }

    @Test func aRecordKeepsTheRateItWasMadeWith() {
        let (book, cash, card, food, _) = sample()
        let store = Store(fileURL: nil, book: book)
        store.save(Record(type: .expense, amount: 5_00, accountID: card, categoryID: food, date: date("2026-11-01")))
        store.save(Record(type: .expense, amount: 5_00, accountID: cash, categoryID: food, date: date("2026-11-01")))
        #expect(store.book.records[0].rate == 10)
        #expect(store.book.records[1].rate == nil)
        let month = Period(mode: .month, anchor: date("2026-11-01")).range
        #expect(store.book.total(.expense, in: month) == 55_00)
        // The dollar gets dearer: November stays as it was, the card's balance is worth more.
        store.setRate("USD", rate: 12)
        #expect(store.book.total(.expense, in: month) == 55_00)
        #expect(store.book.toBase(store.book.balance(of: card), "USD") == 540_00)
        // A record made now counts at the new rate.
        store.save(Record(type: .expense, amount: 1_00, accountID: card, categoryID: food, date: date("2026-11-03")))
        #expect(store.book.total(.expense, in: month) == 67_00)
    }

    @Test func movingARecordToAnotherCurrencyTakesThatCurrencysRate() {
        let (book, cash, card, food, _) = sample()
        let store = Store(fileURL: nil, book: book)
        var record = Record(type: .expense, amount: 5_00, accountID: card, categoryID: food, date: date("2026-11-01"))
        store.save(record)
        record = store.book.records[0]
        record.accountID = cash
        store.save(record)
        #expect(store.book.records[0].rate == nil)
        record = store.book.records[0]
        record.accountID = card
        store.save(record)
        #expect(store.book.records[0].rate == 10)
    }

    @Test func changingTheBaseCurrencyKeepsWhatRecordsWereWorth() {
        let (book, cash, card, food, _) = sample()
        let store = Store(fileURL: nil, book: book)
        store.save(Record(type: .expense, amount: 5_00, accountID: card, categoryID: food, date: date("2026-11-01")))
        store.save(Record(type: .expense, amount: 100_00, accountID: cash, categoryID: food, date: date("2026-11-01")))
        let month = Period(mode: .month, anchor: date("2026-11-01")).range
        #expect(store.book.total(.expense, in: month) == 150_00)
        store.changeBaseCurrency(to: "USD")
        // 150 смн at 10 смн a dollar.
        #expect(store.book.total(.expense, in: month) == 15_00)
        #expect(store.book.records[0].rate == nil)
        store.setRate("TJS", rate: Decimal(string: "0.05")!)
        #expect(store.book.total(.expense, in: month) == 15_00)
    }
}

@Suite struct AuditRemainderTests {
    @Test func deletingAnAccountKeepsOtherAccountsBalances() {
        let (book, cash, card, food, _) = sample()
        let store = Store(fileURL: nil, book: book)
        // 5 $ from the card arrive as 50 смн; 30 смн go to the card as 3 $.
        store.save(Record(type: .transfer, amount: 5_00, accountID: card, toAccountID: cash, toAmount: 50_00, date: date("2026-11-01")))
        store.save(Record(type: .transfer, amount: 30_00, accountID: cash, toAccountID: card, toAmount: 3_00, date: date("2026-11-02")))
        store.save(Record(type: .expense, amount: 2_00, accountID: card, categoryID: food, date: date("2026-11-03")))
        let before = store.book.balance(of: cash)
        #expect(before == 120_00)
        store.delete(account: card)
        #expect(store.book.balance(of: cash) == before)
        #expect(store.book.records.map(\.type) == [.income, .expense])
        #expect(store.book.records.map(\.amount) == [50_00, 30_00])
        #expect(store.book.records.allSatisfy { $0.accountID == cash && $0.toAccountID == nil && $0.toAmount == nil })
    }

    @Test func overduePaymentsStayInTheForecast() throws {
        let (book, cash, _, food, _) = sample()
        var shared = book
        shared.planned = [PlannedPayment(name: "Аренда", amount: 10_00, accountID: cash, categoryID: food,
                                         startDate: date("2026-11-05"), repeatUnit: .none)]
        let month = Period(mode: .month, anchor: date("2026-11-20")).range
        // Due on the 5th, still not recorded on the 20th.
        let forecast = try #require(shared.forecast(to: month, now: date("2026-11-20")))
        #expect(forecast.planned == -10_00)
        shared.skip(shared.planned[0].id)
        #expect(shared.forecast(to: month, now: date("2026-11-20"))?.planned == 0)
    }

    @Test func anOverduePaymentOfThePeriodStaysInTheBudget() {
        let (book, cash, _, food, _) = sample()
        var shared = book
        shared.planned = [PlannedPayment(name: "Базар", amount: 10_00, accountID: cash, categoryID: food,
                                         startDate: date("2026-11-05"), repeatUnit: .none)]
        let budget = Budget(name: "Еда", amount: 100_00, categoryIDs: [food])
        #expect(shared.status(of: budget, at: date("2026-11-20")).planned == 10_00)
        // Last month's leftovers are not this month's plan.
        #expect(shared.status(of: budget, at: date("2026-12-20")).planned == 0)
    }

    @Test func aRecordInTheLastSecondOfTheMonthCountsInTheOverview() throws {
        let (book, cash, _, _, salary) = sample()
        var shared = book
        let calendar = AppCalendar.current
        let december = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 1)))
        shared.records = [Record(type: .income, amount: 70_00, accountID: cash, categoryID: salary, date: december.addingTimeInterval(-0.5))]
        let months = shared.overview(year: 2026, now: date("2026-11-12"))
        #expect(months[10].income == 70_00)
        #expect(months[11].income == 0)
    }

    @Test func aOneDayBudgetCountsInItsMonth() {
        let (book, _, _, _, _) = sample()
        let budget = Budget(name: "Праздник", amount: 300_00, period: .once, start: date("2026-11-10"), end: date("2026-11-10"))
        let november = Period(mode: .month, anchor: date("2026-11-10")).range
        let december = Period(mode: .month, anchor: date("2026-12-10")).range
        #expect(book.budgetAmount(budget, in: november) == 300_00)
        #expect(book.budgetAmount(budget, in: december) == 0)
    }

    @Test func amountsStayFarInsideTheNumberRange() {
        #expect(Money.sanitize("123456789012345678") == "123456789012")
        #expect(Money.sanitize("123456789012345,678") == "123456789012,67")
        #expect(Money.parse("999999999999,99") == 99_999_999_999_999)
        #expect(Money.parse("1000000000000") == nil)
    }

    @Test func aDeletedRepaymentReopensTheDebt() {
        let (book, cash, _, _, _) = sample()
        let store = Store(fileURL: nil, book: book)
        let debt = Debt(direction: .lent, person: "Фаррух", accountID: cash, amount: 20_00, date: date("2026-11-01"))
        store.save(debt)
        store.addRepayment(to: debt.id, amount: 20_00, accountID: cash, date: date("2026-11-05"))
        #expect(store.book.debts[0].state == .closed)
        let repayment = store.book.repayments(of: store.book.debts[0])[0]
        store.delete(record: repayment.id)
        #expect(store.book.debts[0].state == .active)
    }

    @Test func aCurrencyWithoutARateIsListedWhenTheFileOpens() throws {
        var (book, _, _, _, _) = sample()
        book.accounts.append(Account(name: "Евро", currency: "EUR"))
        let loaded = try Store.decode(Store.encode(book))
        #expect(loaded.currencies.contains { $0.code == "EUR" })
    }

    @Test func csvKeepsFormulasAsText() {
        #expect(CSVExport.text("=SUM(A1)") == "'=SUM(A1)")
        #expect(CSVExport.text("-10 скидка") == "'-10 скидка")
        #expect(CSVExport.text("Кофе") == "Кофе")
    }
}

@Suite struct GoalStateTests {
    @Test func anOlderFullGoalMarkedReachedIsStillBeingSavedFor() throws {
        var (book, _, _, _, _) = sample()
        book.goals = [Goal(name: "Отпуск", target: 500_00, saved: 500_00, state: .reached),
                      Goal(name: "Ноутбук", target: 900_00, saved: 0, state: .reached)]
        let loaded = try Store.decode(Store.encode(book))
        #expect(loaded.goals.map(\.state) == [.active, .reached])
    }
}

@Suite struct LockTests {
    @Test func aQuickReturnNeedsNoCheck() {
        let left = date("2026-11-13")
        #expect(AppLock.stillTrusted(leftAt: left, now: left.addingTimeInterval(5)))
        #expect(AppLock.stillTrusted(leftAt: left, now: left.addingTimeInterval(14.9)))
        #expect(!AppLock.stillTrusted(leftAt: left, now: left.addingTimeInterval(15)))
        #expect(!AppLock.stillTrusted(leftAt: left, now: left.addingTimeInterval(600)))
        // Never left while open (locked from the start), or the clock went back: ask.
        #expect(!AppLock.stillTrusted(leftAt: nil, now: left))
        #expect(!AppLock.stillTrusted(leftAt: left, now: left.addingTimeInterval(-30)))
    }
}

@Suite struct EntitlementTests {
    private func book(accounts: Int = 0, budgets: Int = 0, goals: [Goal] = [], debts: [Debt] = []) -> Book {
        var book = Book()
        book.accounts = (0..<accounts).map { Account(name: "Счёт \($0)", currency: "TJS") }
        book.budgets = (0..<budgets).map { Budget(name: "Б\($0)", amount: 100_00) }
        book.goals = goals
        book.debts = debts
        return book
    }

    @Test func categoryChartIsFreeForThisMonthOnly() {
        let free = Entitlements(isPlus: false)
        let month = Period(mode: .month)
        #expect(free.allowsCategoryChart(month))
        #expect(!free.allowsCategoryChart(month.shifted(by: -1)))
        #expect(!free.allowsCategoryChart(Period(mode: .year)))
        #expect(Entitlements(isPlus: true).allowsCategoryChart(month.shifted(by: -1)))
    }

    @Test func freeLimitsStopCreatingNotExisting() {
        let free = Entitlements(isPlus: false)
        #expect(free.canAdd(.accounts, to: book(accounts: 2)))
        #expect(!free.canAdd(.accounts, to: book(accounts: 3)))
        // More than the limit already exists: nothing is removed, only adding is blocked.
        #expect(!free.canAdd(.accounts, to: book(accounts: 7)))
        #expect(!free.canAdd(.budgets, to: book(budgets: 3)))
        #expect(free.canAdd(.budgets, to: book(budgets: 2)))
    }

    @Test func plusHasNoLimits() {
        let plus = Entitlements(isPlus: true)
        #expect(plus.canAdd(.accounts, to: book(accounts: 50)))
        #expect(plus.canAdd(.goals, to: book(goals: [Goal(name: "a", target: 1, saved: 0), Goal(name: "b", target: 1, saved: 0)])))
    }

    @Test func archivedAndFinishedThingsDoNotCount() {
        let free = Entitlements(isPlus: false)
        var withArchived = book(accounts: 3)
        withArchived.accounts[0].archived = true
        #expect(free.canAdd(.accounts, to: withArchived))
        let reached = Goal(name: "Отпуск", target: 100, saved: 0, state: .reached)
        #expect(free.canAdd(.goals, to: book(goals: [reached])))
        #expect(!free.canAdd(.goals, to: book(goals: [reached, Goal(name: "Ноутбук", target: 100, saved: 0)])))
    }

    @Test func photoRoomAndLooksFollowTheSubscription() {
        #expect(Entitlements(isPlus: false).photoLimitBytes == 20 * 1_048_576)
        #expect(Entitlements(isPlus: true).photoLimitBytes == PhotoStore.maxTotalBytes)
        let free = Entitlements(isPlus: false)
        #expect(free.allows(color: .teal))
        #expect(!free.allows(color: .blue))
        #expect(!free.allows(color: .green))
        #expect(free.allows(appearance: .dark))
        #expect(!free.allows(appearance: .black))
        #expect(Entitlements(isPlus: true).allows(appearance: .black))
    }

    @Test func searchByAmountNeedsTheSubscription() {
        var (book, _, _, _, _) = sample()
        book.records = [Record(type: .expense, amount: 450_00, accountID: book.accounts[0].id, date: date("2026-11-10"))]
        var filter = RecordFilter()
        filter.text = "450"
        filter.searchAmounts = true
        #expect(book.records(matching: filter).count == 1)
        filter.searchAmounts = false
        #expect(book.records(matching: filter).isEmpty)
    }
}

@Suite struct ReviewFixTests {
    @Test func goalMoneyMovesToAndFromAnAccount() {
        let (book, cash, card, _, _) = sample()
        let store = Store(fileURL: nil, book: book)
        let goal = Goal(name: "Ноутбук", target: 500_00)
        store.save(goal)
        // 100 TJS in, from the cash account: an expense on it, tied to the goal.
        store.addToGoal(goal.id, amount: 100_00, accountID: cash)
        #expect(store.book.balance(of: cash) == 0)
        let out = store.book.records[0]
        #expect(out.type == .expense && out.goalID == goal.id && out.amount == 100_00)
        #expect(store.book.category(out.categoryID)?.name == DefaultData.goalsCategoryName)
        // 30 TJS back to the dollar card at 10 TJS per dollar: 3 dollars arrive.
        store.addToGoal(goal.id, amount: -30_00, accountID: card)
        #expect(store.book.balance(of: card) == 50_00 + 3_00)
        // Without an account it is only a mark: no record.
        let before = store.book.records.count
        store.addToGoal(goal.id, amount: 10_00)
        #expect(store.book.records.count == before)
        // Taking everything out returns what is left (80) to the account.
        store.completeGoal(goal.id, accountID: cash)
        #expect(store.book.balance(of: cash) == 80_00)
        #expect(store.book.goals[0].state == .reached)
    }

    @Test func aGoalDeletedLeavesItsRecordsUnlinked() {
        let (book, cash, _, _, _) = sample()
        let store = Store(fileURL: nil, book: book)
        let goal = Goal(name: "Отпуск", target: 90_00)
        store.save(goal)
        store.addToGoal(goal.id, amount: 20_00, accountID: cash)
        store.delete(goal: goal.id)
        #expect(store.book.records.count == 1)
        #expect(store.book.records[0].goalID == nil)
    }

    @Test func aDebtYouOweShowsInTheMonthItIsDue() {
        var (book, cash, _, _, _) = sample()
        book.debts = [Debt(direction: .borrowed, person: "Рустам", accountID: cash, amount: 400_00, date: date("2026-11-01"), dueDate: date("2026-12-10"))]
        let months = book.overview(year: 2026, now: date("2026-11-13"))
        #expect(months[11].debts == 400_00, "due in December")
        #expect(months[10].debts == 0)
        // Part paid back: only what is left is still due.
        book.records.append(Record(type: .expense, amount: 100_00, accountID: cash, date: date("2026-11-20"), debtID: book.debts[0].id))
        let later = book.overview(year: 2026, now: date("2026-11-13"))
        #expect(later[10].debts == 100_00, "the repayment, in the month it was made")
        #expect(later[11].debts == 300_00)
    }

    @Test func aDebtYouOweWithoutADueDateShowsOnlyInTheMonthItWasTaken() {
        var (book, cash, _, _, _) = sample()
        book.debts = [Debt(direction: .borrowed, person: "Рустам", accountID: cash, amount: 400_00, date: date("2026-11-05"))]
        let months = book.overview(year: 2026, now: date("2026-11-13"))
        #expect(months[10].debts == 400_00)
        #expect(months[9].debts == 0)
        #expect(months[11].debts == 0)
    }

    @Test func budgetIconsSkipSubcategoriesOfATickedParent() {
        let (book, _, _, food, _) = sample()
        let market = book.categories[1].id
        let budget = Budget(name: "Еда", amount: 100_00, categoryIDs: [food, market])
        #expect(book.budgetCategories(budget).map(\.id) == [food])
        let narrow = Budget(name: "Рынок", amount: 100_00, categoryIDs: [market])
        #expect(book.budgetCategories(narrow).map(\.id) == [market])
    }
}


@Suite struct SavingsForecastTests {
    /// A book with one cash account of 1000 TJS and no history, so only the plans count.
    private func plain() -> (Book, UUID, UUID) {
        var (book, cash, _, food, _) = sample()
        book.accounts.removeAll { $0.id != cash }
        book.records.removeAll()
        book.accounts[0].initialBalance = 1000_00
        return (book, cash, food)
    }
    private let now = date("2026-11-10")
    private var month: DateRange { Period(mode: .month, anchor: date("2026-11-10")).range }

    @Test func theExampleFromTheOwner() {
        var (book, cash, food) = plain()
        book.accounts[0].initialBalance = 10_000_00
        // A loan of 1000 a month, a debt of 500 to pay back, a budget of 4000, and a payment of 300 outside the budget.
        book.loans = [Loan(name: "Кредит", principal: 12_000_00, annualRate: 0, termMonths: 12,
                           start: date("2026-11-01"), firstPayment: date("2026-11-20"), accountID: cash)]
        book.debts = [Debt(direction: .borrowed, person: "Али", accountID: cash, amount: 500_00, date: date("2026-11-01"), dueDate: date("2026-11-25"))]
        book.budgets = [Budget(name: "Еда", amount: 4000_00, categoryIDs: [food])]
        let phone = Category(name: "Связь", icon: "phone", color: 0)
        book.categories.append(phone)
        let other = phone.id
        book.planned = [PlannedPayment(name: "Связь", amount: 300_00, accountID: cash, categoryID: other, startDate: date("2026-11-22"))]
        let forecast = book.forecast(to: month, now: now)
        #expect(forecast?.loans == -1000_00)
        #expect(forecast?.debts == -500_00)
        #expect(forecast?.budgets == -4000_00)
        #expect(forecast?.plannedOutside == -300_00)
        #expect(forecast?.remainder == 4200_00)
        #expect(forecast?.savings == 840_00) // 20 % of what is left
        #expect(forecast?.savings(days: .max) == 840_00)
        #expect(forecast.map { $0.savings(days: 1) == 840_00 / Minor($0.daysLeft) } == true)
        #expect(forecast.map { $0.savings(days: 7) == 840_00 * 7 / Minor($0.daysLeft) } == true)
    }

    @Test func aRecordDatedAheadIsInTheForecastOnce() {
        var (book, cash, food) = plain()
        book.records = [
            Record(type: .expense, amount: 200_00, accountID: cash, categoryID: food, date: date("2026-11-20")),
            Record(type: .expense, amount: 300_00, accountID: cash, categoryID: food, date: date("2026-12-05")),
        ]
        let forecast = book.forecast(to: month, now: now)
        #expect(forecast?.now == 1000_00)
        #expect(forecast?.scheduled == -200_00) // December is past the period
        #expect(forecast?.end == 800_00)
        #expect(forecast?.remainder == 800_00)
        // The budget of the category already counts it as spent: 500 − 200 are left in it.
        book.budgets = [Budget(name: "Еда", amount: 500_00, categoryIDs: [food])]
        #expect(book.forecast(to: month, now: now)?.remainder == 500_00)
    }

    @Test func aPaymentAlsoInsideABudgetCountsOnce() {
        var (book, cash, food) = plain()
        // Internet: a monthly payment of 100 and a budget of 100 on the same category.
        book.planned = [PlannedPayment(name: "Интернет", amount: 100_00, accountID: cash, categoryID: food, startDate: date("2026-11-20"))]
        book.budgets = [Budget(name: "Интернет", amount: 100_00, categoryIDs: [food])]
        let forecast = book.forecast(to: month, now: now)
        #expect(forecast?.budgets == -100_00) // the budget holds the payment: not shown twice
        #expect(forecast?.plannedOutside == 0)
        #expect(forecast?.remainder == 900_00) // 1000 − 100, not 1000 − 200
    }

    @Test func aBudgetBeyondItsPaymentKeepsTheRest() {
        var (book, cash, food) = plain()
        book.planned = [PlannedPayment(name: "Интернет", amount: 100_00, accountID: cash, categoryID: food, startDate: date("2026-11-20"))]
        book.budgets = [Budget(name: "Еда", amount: 300_00, categoryIDs: [food])]
        let forecast = book.forecast(to: month, now: now)
        #expect(forecast?.budgets == -300_00) // 200 free + the 100 payment inside it
        #expect(forecast?.plannedOutside == 0)
        #expect(forecast?.remainder == 700_00)
    }

    @Test func spendingAlreadyDoneInABudgetIsNotReservedAgain() {
        var (book, cash, food) = plain()
        book.records.append(Record(type: .expense, amount: 120_00, accountID: cash, categoryID: food, date: date("2026-11-05")))
        book.budgets = [Budget(name: "Еда", amount: 300_00, categoryIDs: [food])]
        let forecast = book.forecast(to: month, now: now)
        // 1000 start − 120 spent = 880; the budget has 180 left.
        #expect(forecast?.budgets == -180_00)
        #expect(forecast?.remainder == 700_00)
    }

    @Test func aBudgetInsideABroaderOneIsSkipped() {
        var (book, cash, food) = plain()
        _ = cash
        book.budgets = [Budget(name: "Всё", amount: 500_00), Budget(name: "Еда", amount: 200_00, categoryIDs: [food])]
        let forecast = book.forecast(to: month, now: now)
        #expect(forecast?.budgets == -500_00) // only the broad one is reserved
        #expect(forecast?.remainder == 500_00)
    }

    @Test func owingDebtsDueInThePeriodAreSubtractedButLentOnesAreNot() {
        var (book, cash, _) = plain()
        book.debts = [
            Debt(direction: .borrowed, person: "Али", accountID: cash, amount: 150_00, date: date("2026-11-01"), dueDate: date("2026-11-25")),
            Debt(direction: .borrowed, person: "Боб", accountID: cash, amount: 80_00, date: date("2026-11-01"), dueDate: date("2026-12-25")),
            Debt(direction: .lent, person: "Вали", accountID: cash, amount: 200_00, date: date("2026-11-01"), dueDate: date("2026-11-20")),
        ]
        let forecast = book.forecast(to: month, now: now)
        #expect(forecast?.debts == -150_00)
        #expect(forecast?.remainder == 850_00)
    }

    @Test func nothingIsOfferedWhenTheRemainderIsNegative() {
        var (book, cash, food) = plain()
        book.planned = [PlannedPayment(name: "Аренда", amount: 1500_00, accountID: cash, categoryID: food, startDate: date("2026-11-20"))]
        let forecast = book.forecast(to: month, now: now)
        #expect(forecast?.remainder == -500_00)
        #expect(forecast?.savings == 0)
    }

    @Test func goalDepositsAreNotEverydaySpending() {
        var (book, cash, food) = plain()
        _ = food
        let goal = Goal(name: "Отпуск", target: 5000_00)
        book.goals = [goal]
        book.records.append(Record(type: .expense, amount: 300_00, accountID: cash, categoryID: nil, date: date("2026-11-05"), goalID: goal.id))
        let forecast = book.forecast(to: month, now: now)
        #expect(forecast?.usual == 0)
        #expect(forecast?.uncovered == 0)
    }
}


@Suite struct BudgetAdviceTests {
    private let now = date("2026-11-20")

    /// A book with one cash account and expenses from August on, so August, September and October are full.
    private func plain() -> (Book, UUID, UUID, UUID) {
        var (book, cash, _, food, _) = sample()
        book.accounts.removeAll { $0.id != cash }
        book.records.removeAll()
        let cafe = Category(name: "Кафе", icon: "fork.knife", color: 1)
        book.categories.append(cafe)
        return (book, cash, food, cafe.id)
    }

    private func spend(_ book: inout Book, _ amount: Minor, _ cash: UUID, _ category: UUID, _ day: String) {
        book.records.append(Record(type: .expense, amount: amount, accountID: cash, categoryID: category, date: date(day)))
    }

    @Test func theMiddleMonthIsUsedNotTheAverage() {
        var (book, cash, food, _) = plain()
        spend(&book, 1000_00, cash, food, "2026-08-01")
        spend(&book, 1100_00, cash, food, "2026-09-10")
        spend(&book, 3000_00, cash, food, "2026-10-10")
        spend(&book, 500_00, cash, food, "2026-11-05") // the current month is not counted
        let advice = book.budgetAdvice(now: now)
        #expect(advice.months == 3)
        #expect(advice.items.first?.typical == 1100_00)
        #expect(advice.items.first?.amount(.usual, essential: false) == 1100_00)
    }

    @Test func modesCutOnlyWhatIsNotEssential() {
        var (book, cash, food, _) = plain()
        for day in ["2026-08-01", "2026-09-01", "2026-10-01"] { spend(&book, 1000_00, cash, food, day) }
        let item = book.budgetAdvice(now: now).items[0]
        #expect(item.amount(.thrifty, essential: false) == 900_00)
        #expect(item.amount(.strict, essential: false) == 800_00)
        #expect(item.amount(.strict, essential: true) == 1000_00)
    }

    @Test func aPlannedPaymentIsNeitherCutNorCountedTwice() {
        var (book, cash, food, _) = plain()
        for day in ["2026-08-01", "2026-09-01", "2026-10-01"] { spend(&book, 1000_00, cash, food, day) }
        // 600 of those 1000 are a planned payment.
        book.planned = [PlannedPayment(name: "Доставка", amount: 600_00, accountID: cash, categoryID: food, startDate: date("2026-12-01"))]
        let item = book.budgetAdvice(now: now).items[0]
        #expect(item.planned == 600_00)
        #expect(item.amount(.usual, essential: false) == 1000_00) // not 1600
        #expect(item.amount(.strict, essential: false) == 950_00) // 600 + 80 % of 400 = 920, rounded up
    }

    @Test func aFullyPlannedCategoryHasNothingToCut() {
        var (book, cash, food, _) = plain()
        for day in ["2026-08-01", "2026-09-01", "2026-10-01"] { spend(&book, 600_00, cash, food, day) }
        book.planned = [PlannedPayment(name: "Доставка", amount: 600_00, accountID: cash, categoryID: food, startDate: date("2026-12-01"))]
        let item = book.budgetAdvice(now: now).items[0]
        #expect(!item.canBeCut)
        #expect(item.amount(.strict, essential: false) == item.amount(.usual, essential: false))
    }

    @Test func goalsDebtsAndLoansAreLeftOut() {
        var (book, cash, food, _) = plain()
        for day in ["2026-08-01", "2026-09-01", "2026-10-01"] {
            spend(&book, 100_00, cash, food, day)
            book.records.append(Record(type: .expense, amount: 900_00, accountID: cash, categoryID: food, date: date(day), goalID: UUID()))
            book.records.append(Record(type: .expense, amount: 900_00, accountID: cash, categoryID: food, date: date(day), debtID: UUID()))
            book.records.append(Record(type: .expense, amount: 900_00, accountID: cash, categoryID: food, date: date(day), loanID: UUID()))
        }
        #expect(book.budgetAdvice(now: now).items.first?.typical == 100_00)
        #expect(book.typicalSpending(categoryIDs: [food], now: now) == 100_00)
    }

    @Test func smallAndRareCategoriesShareOneBudget() {
        var (book, cash, food, cafe) = plain()
        for day in ["2026-08-01", "2026-09-01", "2026-10-01"] { spend(&book, 5000_00, cash, food, day) }
        spend(&book, 90_00, cash, cafe, "2026-09-02") // once in three months
        let advice = book.budgetAdvice(now: now)
        #expect(advice.items.count == 2)
        let rest = advice.items.last
        #expect(rest?.id == BudgetAdvice.restID)
        #expect(rest?.typical == 30_00)
        #expect(rest?.categoryIDs.contains(cafe) == true)
    }

    @Test func withoutAFullMonthThereIsNoAdvice() {
        var (book, cash, food, _) = plain()
        spend(&book, 100_00, cash, food, "2026-11-02")
        #expect(book.budgetAdvice(now: now).months == 0)
        #expect(book.typicalSpending(categoryIDs: [food], now: now) == nil)
    }

    @Test func applyingUpdatesAnExistingBudgetAndAddsTheOthers() {
        var (book, cash, food, cafe) = plain()
        for day in ["2026-08-01", "2026-09-01", "2026-10-01"] {
            spend(&book, 1000_00, cash, food, day)
            spend(&book, 400_00, cash, cafe, day)
        }
        book.budgets = [Budget(name: "Еда", amount: 700_00, categoryIDs: [food])]
        let advice = book.budgetAdvice(now: now)
        let first = advice.items[0]
        #expect(first.existingAmount == 700_00)
        let store = Store(fileURL: nil, book: book)
        store.applyBudgets(advice.items.map { (existingID: $0.existingID, name: $0.name, categoryIDs: $0.categoryIDs, amount: $0.amount(.usual, essential: false)) })
        #expect(store.book.budgets.count == 2)
        #expect(store.book.budgets[0].name == "Еда")
        #expect(store.book.budgets[0].amount == 1000_00)
        #expect(store.book.budgets[1].amount == 400_00)
        // Asking again finds both, so nothing is doubled.
        #expect(store.book.budgetAdvice(now: now).items.allSatisfy { $0.existingID != nil })
    }

    @Test func aCategoryInsideAWiderBudgetSaysSo() {
        var (book, cash, food, cafe) = plain()
        for day in ["2026-08-01", "2026-09-01", "2026-10-01"] {
            spend(&book, 1000_00, cash, food, day)
            spend(&book, 400_00, cash, cafe, day)
        }
        book.budgets = [Budget(name: "Еда", amount: 2000_00, categoryIDs: [food, cafe])]
        let items = book.budgetAdvice(now: now).items
        #expect(items.allSatisfy { $0.coveredBy == "Еда" && $0.existingID == nil })
    }

    @Test func oldBudgetsOfTheSameSpendingAreReplacedNotDoubled() {
        var (book, cash, food, cafe) = plain()
        for day in ["2026-08-01", "2026-09-01", "2026-10-01"] {
            spend(&book, 1000_00, cash, food, day)
            spend(&book, 400_00, cash, cafe, day)
        }
        let other = Category(name: "Такси", icon: "car", color: 2)
        book.categories.append(other)
        book.budgets = [
            Budget(name: "Еда", amount: 2000_00, categoryIDs: [food, cafe]),       // covered completely
            Budget(name: "Еда и такси", amount: 900_00, categoryIDs: [food, other.id]), // only in part
            Budget(name: "Всё", amount: 5000_00),                                   // all spending: left alone
            Budget(name: "Неделя", amount: 100_00, period: .week, categoryIDs: [food]), // another period
        ]
        let items = book.budgetAdvice(now: now).items
        let overlapping = book.budgetsOverlapping(items)
        #expect(overlapping.map(\.budget.name) == ["Еда", "Еда и такси"])
        #expect(overlapping.map(\.whollyReplaced) == [true, false])

        let store = Store(fileURL: nil, book: book)
        store.applyBudgets(items.map { (existingID: $0.existingID, name: $0.name, categoryIDs: $0.categoryIDs, amount: $0.amount(.usual, essential: false)) },
                           removing: Set(overlapping.filter(\.whollyReplaced).map(\.id)))
        let names = store.book.budgets.map(\.name)
        #expect(!names.contains("Еда"))
        #expect(names.contains("Еда и такси") && names.contains("Всё") && names.contains("Неделя"))
        // Asking again offers nothing new to add for what was just made.
        #expect(store.book.budgetAdvice(now: now).items.allSatisfy { $0.existingID != nil })
    }

    @Test func theLimitIsRoundedUpToARoundNumber() {
        #expect(BudgetAdvice.roundedUp(1_180_00) == 1_200_00)
        #expect(BudgetAdvice.roundedUp(430_00) == 450_00)
        #expect(BudgetAdvice.roundedUp(62_00) == 65_00)
        #expect(BudgetAdvice.roundedUp(0) == 0)
    }
}

struct BalanceTrendSpeedTests {
    @Test func oneWalkGivesTheSameBalancesAsAskingForEachDate() {
        let book = DemoData.book()
        let now = Date.now
        let dates = (0..<20).map { now.addingTimeInterval(Double(-$0) * 86400) }
        #expect(book.totalBalances(before: dates) == dates.map { book.totalBalance(at: $0) })
    }
}
