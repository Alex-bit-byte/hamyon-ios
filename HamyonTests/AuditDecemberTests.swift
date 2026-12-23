import Foundation
import LocalAuthentication
import Testing
@testable import Hamyon

/// The findings of the December 2026 audit, one test or more for each.
struct AuditDecemberTests {
    private let day: TimeInterval = 86_400

    /// Base TJS, a cash account, a USD card (rate 10), one category for spending.
    private func sample() -> (store: Store, cash: UUID, card: UUID, food: UUID) {
        var book = Book()
        book.isSetUp = true
        book.currencies = [Currency(code: "TJS", rate: 1), Currency(code: "USD", rate: 10)]
        let cash = Account(name: "Наличные", currency: "TJS", initialBalance: 1_000_00)
        let card = Account(name: "Карта", kind: .card, currency: "USD", initialBalance: 1_000_00)
        book.accounts = [cash, card]
        let food = Category(name: "Продукты", icon: "cart", color: 0)
        book.categories = [food, Category(name: "Рынок", parentID: food.id, icon: "carrot", color: 0)]
        return (Store(fileURL: nil, book: book), cash.id, card.id, food.id)
    }

    private func loan(_ account: UUID, firstPayment: Date) -> Loan {
        Loan(name: "Кредит", principal: 10_000_00, annualRate: 24, termMonths: 12, start: firstPayment, firstPayment: firstPayment, accountID: account)
    }

    // MARK: Loans

    @Test func paymentsBeforeTodayCountAsMade() {
        let first = AppCalendar.current.date(byAdding: .month, value: -11, to: .now)!
        #expect(LoanMath.pastPayments(firstPayment: first, termMonths: 24) == 11)
        #expect(LoanMath.pastPayments(firstPayment: first, termMonths: 6) == 6)
        #expect(LoanMath.pastPayments(firstPayment: .now, termMonths: 24) == 0)
    }

    @Test func anExtraPaymentDoesNotChangeAPaymentMadeEarly() throws {
        let (store, cash, _, _) = sample()
        let item = loan(cash, firstPayment: .now.addingTimeInterval(3 * day))
        store.save(item)
        store.payNextInstallment(of: item.id)
        let paid = try #require(store.book.records.last?.amount)
        let before = store.book.summary(of: store.book.allLoans[0]).remaining
        store.addExtraPayment(to: item.id, amount: 5_000_00, date: .now)
        let after = store.book.summary(of: store.book.allLoans[0])
        #expect(after.schedule[0].payment == paid)
        #expect(after.remaining == before - 5_000_00)
    }

    @Test func aDeletedLoanPaymentIsOwedAgain() throws {
        let (store, cash, _, _) = sample()
        let item = loan(cash, firstPayment: .now.addingTimeInterval(3 * day))
        store.save(item)
        store.payNextInstallment(of: item.id)
        store.addExtraPayment(to: item.id, amount: 5_000_00, date: .now)
        let payment = try #require(store.book.records.first { !$0.note.hasPrefix(Book.extraPaymentNote) })
        store.delete(record: payment.id)
        #expect(store.book.allLoans[0].handled == 0)
        #expect(store.book.summary(of: store.book.allLoans[0]).remaining == 5_000_00)
        store.delete(record: store.book.records[0].id)
        #expect(store.book.allLoans[0].extras.isEmpty)
        #expect(store.book.summary(of: store.book.allLoans[0]).remaining == 10_000_00)
    }

    @Test func aDeletedAutomaticPaymentDoesNotComeBackByItself() throws {
        let (store, cash, _, _) = sample()
        var item = loan(cash, firstPayment: .now.addingTimeInterval(-day))
        item.autoPay = true
        store.save(item)
        let made = try #require(store.book.records.first)
        #expect(store.book.deletionNote(for: [made.id]).contains("автоматическим"))
        store.delete(record: made.id)
        store.runDuePayments()
        #expect(store.book.records.isEmpty)
        #expect(store.book.allLoans[0].handled == 0)
        #expect(!store.book.allLoans[0].autoPay)
    }

    @Test func aLongScheduleStillClosesTheDebt() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let schedule = LoanMath.schedule(principal: 500_000_00, annualRate: 18, termMonths: 360, scheme: .annuity, firstPayment: start,
                                         extras: [LoanExtraPayment(date: start.addingTimeInterval(400 * day), amount: 100_000_00)])
        #expect(schedule.last?.balanceAfter == 0)
        #expect(schedule.reduce(0) { $0 + $1.principal } == 400_000_00)
        #expect(Set(schedule.prefix(13).map(\.payment)).count == 1)
        #expect(schedule[20].payment < schedule[0].payment)
    }

    // MARK: Goals and debts

    @Test func aDeletedDepositLeavesTheGoal() throws {
        let (store, cash, card, _) = sample()
        let goal = Goal(name: "Отпуск", target: 1_000_00)
        store.save(goal)
        store.addToGoal(goal.id, amount: 100_00, accountID: cash)
        // 33,33 does not divide evenly into dollars: nothing may be left behind.
        store.addToGoal(goal.id, amount: 33_33, accountID: card)
        store.delete(record: try #require(store.book.records.last?.id))
        #expect(store.book.goals[0].saved == 100_00)
        var record = try #require(store.book.records.first)
        record.amount = 60_00
        store.save(record)
        #expect(store.book.goals[0].saved == 60_00)
        store.delete(record: record.id)
        #expect(store.book.goals[0].saved == 0)
        #expect(store.book.goals[0].deposits?.reduce(0) { $0 + $1.amount } == 0)
    }

    @Test func aDeletedWithdrawalReturnsToTheGoal() throws {
        let (store, cash, _, _) = sample()
        let goal = Goal(name: "Отпуск", target: 100_00)
        store.save(goal)
        store.addToGoal(goal.id, amount: 100_00, accountID: cash)
        store.completeGoal(goal.id, accountID: cash)
        store.delete(record: try #require(store.book.records.last?.id))
        #expect(store.book.goals[0].saved == 100_00)
        #expect(store.book.goals[0].state == .active)
    }

    @Test func aDebtFollowsItsRepayments() throws {
        let (store, cash, _, _) = sample()
        let debt = Debt(direction: .lent, person: "Фаррух", accountID: cash, amount: 100_00, date: .now)
        store.save(debt)
        store.addRepayment(to: debt.id, amount: 100_00, accountID: cash, date: .now)
        #expect(store.book.debts[0].state == .closed)
        var repayment = try #require(store.book.records.last)
        repayment.amount = 40_00
        store.save(repayment)
        #expect(store.book.debts[0].state == .active)
        repayment.amount = 100_00
        store.save(repayment)
        #expect(store.book.debts[0].state == .closed)
        store.eraseRecords(inMonthOf: .now)
        #expect(store.book.debts[0].state == .active)
    }

    @Test func aDebtClosedByHandStaysClosed() throws {
        let (store, cash, _, _) = sample()
        let debt = Debt(direction: .lent, person: "Фаррух", accountID: cash, amount: 100_00, date: .now)
        store.save(debt)
        store.addRepayment(to: debt.id, amount: 40_00, accountID: cash, date: .now)
        store.setState(.closed, debt: debt.id)
        var repayment = try #require(store.book.records.last)
        repayment.note = "Наличными"
        store.save(repayment)
        #expect(store.book.debts[0].state == .closed)
    }

    // MARK: Budgets, templates, prices, rates

    @Test func aBudgetWithoutItsOnlyFilterGoesInsteadOfCountingEverything() throws {
        let (store, _, card, food) = sample()
        let market = try #require(store.book.children(of: food).first?.id)
        let label = RecordLabel(name: "Дача", color: 0)
        store.save(label)
        store.save(Budget(name: "Еда", amount: 1_00, categoryIDs: [food]))
        store.save(Budget(name: "Рынок", amount: 1_00, categoryIDs: [market]))
        store.save(Budget(name: "Карта", amount: 1_00, categoryIDs: [], accountIDs: [card]))
        store.save(Budget(name: "Дача", amount: 1_00, categoryIDs: [], labelIDs: [label.id]))
        store.save(Budget(name: "Всё", amount: 1_00, categoryIDs: []))
        #expect(store.book.budgetsNote(removing: [market]).contains("«Рынок»"))
        store.delete(category: food)
        #expect(store.book.budgets.map(\.name) == ["Карта", "Дача", "Всё"])
        #expect(store.book.deletionMessage(account: card).contains("«Карта»"))
        store.delete(account: card)
        store.delete(label: label.id)
        #expect(store.book.budgets.map(\.name) == ["Всё"])
    }

    @Test func aTemplateForgetsADeletedAccount() {
        let (store, cash, card, _) = sample()
        store.save(RecordTemplate(name: "На карту", type: .transfer, accountID: cash, toAccountID: card))
        store.delete(account: card)
        #expect(store.book.templates[0].toAccountID == nil)
        #expect(store.book.templates[0].accountID == cash)
    }

    @Test func shoppingPricesFollowTheBaseCurrency() {
        let (store, _, _, _) = sample()
        store.update {
            $0.shopping = [ShoppingList(name: "Дом", items: [ShoppingItem(name: "Рис", price: 50_00)],
                                        staples: [ShoppingItem(name: "Чай", price: 20_00)], prices: ["рис": 50_00])]
        }
        store.changeBaseCurrency(to: "USD")
        #expect(store.book.shopping?[0].items[0].price == 5_00)
        #expect(store.book.shopping?[0].staples[0].price == 2_00)
        #expect(store.book.shopping?[0].prices["рис"] == 5_00)
    }

    @Test func aCopyTakesTodaysRateAndIsNotASecondRepayment() throws {
        let (store, _, card, food) = sample()
        store.save(Record(type: .expense, amount: 10_00, accountID: card, categoryID: food, date: .now.addingTimeInterval(-day)))
        store.setRate("USD", rate: 12)
        let original = store.book.records[0]
        #expect(store.book.inBase(original) == 100_00)
        store.duplicate(record: original.id)
        #expect(store.book.inBase(try #require(store.book.records.last)) == 120_00)
        let debt = Debt(direction: .borrowed, person: "Брат", accountID: card, amount: 50_00, date: .now)
        store.save(debt)
        store.addRepayment(to: debt.id, amount: 10_00, accountID: card, date: .now)
        store.duplicate(record: try #require(store.book.records.last?.id))
        #expect(store.book.remaining(store.book.debts[0]) == 40_00)
    }

    // MARK: Safety

    @Test func deletingAnAccountSaysWhatGoesAndKeepsACopy() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let (source, _, card, _) = sample()
        let store = Store(fileURL: folder.appendingPathComponent("hamyon.json"), book: source.book)
        store.save(Debt(direction: .lent, person: "Фаррух", accountID: card, amount: 1_00, date: .now))
        store.save(loan(card, firstPayment: .now.addingTimeInterval(day)))
        let message = store.book.deletionMessage(account: card)
        #expect(message.contains("долги (1)") && message.contains("кредиты (1)"))
        store.delete(account: card)
        // The copy holds the very last change, although the file is written in the background.
        let copy = try Store.decode(Data(contentsOf: try #require(store.snapshots().first).url))
        #expect(copy.debts.count == 1)
        #expect(copy.loans?.count == 1)
        store.flush()
        #expect(Store(fileURL: folder.appendingPathComponent("hamyon.json")).book.accounts.count == 1)
    }

    @Test func manyChangesInARowEndUpInTheFile() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: file) }
        let (source, cash, _, food) = sample()
        let store = Store(fileURL: file, book: source.book)
        for amount in 1...50 { store.save(Record(type: .expense, amount: Minor(amount), accountID: cash, categoryID: food, date: .now)) }
        store.flush()
        #expect(try Store.decode(Data(contentsOf: file)).records.map(\.amount) == (1...50).map { Minor($0) })
    }

    @Test func aPhotoNameCannotLeaveTheFolder() {
        let folder = PhotoStore.directory.standardizedFileURL.path
        for name in ["../victim.json", "../../a.jpg", "..", ".", "", "/", "/etc/hosts", "a/../../b.jpg"] {
            let path = PhotoStore.url(for: name).standardizedFileURL
            #expect(path.deletingLastPathComponent().path == folder, "\(name)")
            #expect(path.path != folder, "\(name)")
        }
        #expect(PhotoStore.url(for: "a.jpg").lastPathComponent == "a.jpg")
    }

    @Test func budgetAlertsSurviveANewSchedule() {
        #expect(!Reminders.isScheduled("hamyon.budget.1.over"))
        #expect(Reminders.isScheduled("hamyon.loan.1.0.day"))
        #expect(!Reminders.isScheduled("other"))
    }

    @Test func onlyAMissingPasscodeOpensWithoutACheck() {
        #expect(AppLock.nothingToCheck(NSError(domain: LAErrorDomain, code: LAError.Code.passcodeNotSet.rawValue)))
        #expect(!AppLock.nothingToCheck(NSError(domain: LAErrorDomain, code: LAError.Code.biometryLockout.rawValue)))
        #expect(!AppLock.nothingToCheck(NSError(domain: LAErrorDomain, code: LAError.Code.userCancel.rawValue)))
        #expect(!AppLock.nothingToCheck(nil))
    }

    @Test func namesAreNotFormulasInTheTable() {
        let (store, cash, _, food) = sample()
        let label = RecordLabel(name: "=1+1", color: 0)
        store.save(label)
        store.update { $0.accounts[0].name = "@счёт"; $0.categories[0].name = "+еда" }
        store.save(Record(type: .expense, amount: 1_00, accountID: cash, categoryID: food, date: .now, labelIDs: [label.id]))
        let row = CSVExport.records(store.book).split(separator: "\n")[1]
        #expect(row.contains(";'=1+1;") && row.contains(";'@счёт;") && row.contains(";'+еда;"))
    }
}
