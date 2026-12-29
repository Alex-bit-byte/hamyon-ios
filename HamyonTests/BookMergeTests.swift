import Foundation
import Testing
@testable import Hamyon

/// Two devices that started from the same book, changed it apart and meet again.
@MainActor
struct BookMergeTests {
    /// A device: edits go through `Store`, at the time given.
    private struct Device {
        var book: Book
        mutating func edit(_ minute: Int, _ change: (inout Book) -> Void) {
            let old = book
            change(&book)
            book.track(changesFrom: old, now: BookMergeTests.time(minute))
        }
    }

    static func time(_ minute: Int) -> Date { Date(timeIntervalSince1970: 1_790_000_000 + Double(minute) * 60) }

    private func start(_ change: (inout Book) -> Void = { _ in }) -> Book {
        var device = Device(book: Book())
        device.edit(0) { $0 = DefaultData.book(base: "TJS") }
        device.edit(1) { book in
            book.currencies.append(Currency(code: "USD", rate: 10))
            book.accounts.append(Account(name: "Карта", kind: .card, currency: "TJS", initialBalance: 1000_00, order: 1))
            change(&book)
        }
        return device.book
    }

    /// Both directions of the meeting give the same money and the same things.
    private func meet(_ base: Book?, _ a: Book, _ b: Book) -> Book {
        let one = Book.merged(base: base, local: a, remote: b, now: Self.time(1000))
        let two = Book.merged(base: base, local: b, remote: a, now: Self.time(1000))
        #expect(Set(one.records.map(\.id)) == Set(two.records.map(\.id)))
        #expect(one.accounts.reduce(0) { $0 + one.balance(of: $1.id) } == two.accounts.reduce(0) { $0 + two.balance(of: $1.id) })
        #expect(one.goals.map(\.saved).sorted() == two.goals.map(\.saved).sorted())
        // What was merged is not changed by meeting the same book again.
        #expect(Book.merged(base: b, local: one, remote: b) == one)
        #expect(Book.merged(base: base, local: one, remote: one) == one)
        return one
    }

    private func expense(_ amount: Minor, _ book: Book, minute: Int = 1) -> Record {
        Record(type: .expense, amount: amount, accountID: book.accounts[0].id, categoryID: book.categories[0].id, date: Self.time(minute))
    }

    // MARK: Records

    @Test func recordsAddedApartAreAllKept() {
        let base = start()
        var a = Device(book: base), b = Device(book: base)
        a.edit(10) { $0.records.append(expense(5_00, base)) }
        b.edit(11) { $0.records.append(expense(7_00, base)) }
        #expect(meet(base, a.book, b.book).records.map(\.amount).sorted() == [5_00, 7_00])
    }

    @Test func differentFieldsOfOneRecordAreBothKept() {
        let base = start { $0.records.append(expense(5_00, $0)) }
        var a = Device(book: base), b = Device(book: base)
        a.edit(10) { $0.records[0].amount = 9_00 }
        b.edit(11) { $0.records[0].note = "Обед"; $0.records[0].categoryID = base.categories[1].id }
        let record = meet(base, a.book, b.book).records[0]
        #expect(record.amount == 9_00)
        #expect(record.note == "Обед")
        #expect(record.categoryID == base.categories[1].id)
    }

    @Test func theLaterChangeOfOneFieldWins() {
        let base = start { $0.records.append(expense(5_00, $0)) }
        var a = Device(book: base), b = Device(book: base)
        a.edit(10) { $0.records[0].amount = 9_00 }
        b.edit(11) { $0.records[0].amount = 8_00 }
        #expect(meet(base, a.book, b.book).records[0].amount == 8_00)
    }

    @Test func amountAndAccountComeFromOneDevice() {
        let base = start { book in
            book.accounts.append(Account(name: "Доллары", currency: "USD", order: 2))
            book.records.append(expense(100_00, book))
        }
        var a = Device(book: base), b = Device(book: base)
        a.edit(10) { $0.records[0].amount = 120_00 }
        b.edit(11) { $0.records[0].accountID = base.accounts[2].id; $0.records[0].amount = 10_00 }
        let record = meet(base, a.book, b.book).records[0]
        #expect(record.accountID == base.accounts[2].id)
        #expect(record.amount == 10_00)
        #expect(record.rate == 10)
    }

    @Test func aDeletedRecordStaysDeletedAndALaterEditBringsItBack() {
        let base = start { $0.records = [expense(1_00, $0), expense(2_00, $0)] }
        var a = Device(book: base), b = Device(book: base)
        a.edit(10) { $0.records.removeAll() }
        b.edit(9) { $0.records[0].note = "раньше" }
        #expect(meet(base, a.book, b.book).records.isEmpty)
        b.edit(12) { $0.records[1].amount = 3_00 }
        #expect(meet(base, a.book, b.book).records.map(\.amount) == [3_00])
    }

    @Test func removingALabelDoesNotBringBackADeletedRecord() {
        let label = RecordLabel(name: "Поездка")
        let base = start { book in
            var record = expense(1_00, book)
            record.labelIDs = [label.id]
            book.labels = [label]
            book.records = [record]
        }
        var a = Device(book: base), b = Device(book: base)
        a.edit(10) { $0.records.removeAll() }
        b.edit(20) { $0.labels = []; $0.records[0].labelIDs = [] }
        #expect(meet(base, a.book, b.book).records.isEmpty)
    }

    @Test func labelsPutAndTakenApart() {
        let labels = ["А", "Б", "В"].map { RecordLabel(name: $0) }
        let base = start { book in
            var record = expense(1_00, book)
            record.labelIDs = [labels[0].id]
            book.labels = labels
            book.records = [record]
        }
        var a = Device(book: base), b = Device(book: base)
        a.edit(10) { $0.records[0].labelIDs = [labels[0].id, labels[1].id] }
        b.edit(11) { $0.records[0].labelIDs = [labels[2].id] }
        #expect(Set(meet(base, a.book, b.book).records[0].labelIDs) == [labels[1].id, labels[2].id])
    }

    // MARK: References

    @Test func anAccountComesBackWhenTheOtherDeviceWroteToIt() {
        let base = start()
        let card = base.accounts[1].id
        var a = Device(book: base), b = Device(book: base)
        a.edit(10) { $0.accounts.removeAll { $0.id == card } }
        b.edit(9) { $0.records.append(Record(type: .expense, amount: 5_00, accountID: card, date: Self.time(9))) }
        let book = meet(base, a.book, b.book)
        #expect(book.account(card) != nil)
        #expect(book.balance(of: card) == 995_00)
        #expect(book.deleted?.contains { $0.id == card.uuidString } != true)
    }

    @Test func aDeletedCategoryLeavesNoTraceInRecordsAndBudgets() {
        let base = start { book in
            let child = book.categories.first { $0.parentID != nil }!
            book.budgets = [Budget(name: "Одна", amount: 100_00, categoryIDs: [child.id])]
        }
        let child = base.categories.first { $0.parentID != nil }!
        var a = Device(book: base), b = Device(book: base)
        a.edit(10) { $0.removeFromBudgets([child.id]); $0.categories.removeAll { $0.id == child.id } }
        b.edit(11) { book in
            var record = expense(5_00, book)
            record.categoryID = child.id
            book.records.append(record)
            book.budgets[0].amount = 200_00
        }
        let book = meet(base, a.book, b.book)
        #expect(book.records[0].categoryID == child.parentID)
        #expect(book.budgets.isEmpty, "a budget without its only category would count everything")
    }

    @Test func categoriesNeverMakeACircle() {
        let base = start { $0.categories += [Category(name: "Х", icon: "star", color: 0), Category(name: "Й", icon: "star", color: 0)] }
        let x = base.categories.first { $0.name == "Х" }!.id, y = base.categories.first { $0.name == "Й" }!.id
        var a = Device(book: base), b = Device(book: base)
        a.edit(10) { book in book.categories[book.categories.firstIndex { $0.id == x }!].parentID = y }
        b.edit(11) { book in book.categories[book.categories.firstIndex { $0.id == y }!].parentID = x }
        let book = meet(base, a.book, b.book)
        #expect([x, y].compactMap { book.category($0)?.parentID }.count == 1)
    }

    // MARK: Goals, debts, loans, payments

    @Test func depositsFromTwoDevicesAddUp() {
        let base = start { $0.goals = [Goal(name: "Отпуск", target: 1000_00, saved: 100_00, deposits: [GoalEntry(date: Self.time(0), amount: 100_00)])] }
        var a = Device(book: base), b = Device(book: base)
        a.edit(10) { $0.goals[0].saved += 50_00; $0.goals[0].recordDeposit(now: Self.time(10)) }
        b.edit(11) { $0.goals[0].saved += 70_00; $0.goals[0].recordDeposit(now: Self.time(11)); $0.goals[0].name = "Море" }
        let goal = meet(base, a.book, b.book).goals[0]
        #expect(goal.saved == 220_00)
        #expect(goal.name == "Море")
        #expect(goal.deposits?.count == 3)
    }

    @Test func aGoalEmptiedOnBothDevicesIsEmptyAndStaysCorrect() {
        let base = start { $0.goals = [Goal(name: "Отпуск", target: 100_00, saved: 100_00, deposits: [GoalEntry(date: Self.time(0), amount: 100_00)])] }
        var a = Device(book: base), b = Device(book: base)
        for minute in [10, 11] {
            func empty(_ book: inout Book) { book.goals[0].saved = 0; book.goals[0].recordDeposit(now: Self.time(minute)); book.goals[0].state = .reached }
            if minute == 10 { a.edit(minute, empty) } else { b.edit(minute, empty) }
        }
        var goal = meet(base, a.book, b.book).goals[0]
        #expect(goal.saved == 0)
        #expect(goal.state == .reached)
        goal.saved = 30_00
        goal.recordDeposit()
        #expect(goal.deposits?.last?.amount == 30_00)
    }

    @Test func oneGoalRecordDeletedOnBothDevicesIsTakenOutOnce() {
        let base = start { book in
            let goal = Goal(name: "Отпуск", target: 1000_00, saved: 150_00,
                            deposits: [GoalEntry(date: Self.time(0), amount: 100_00), GoalEntry(date: Self.time(0), amount: 50_00)])
            var record = expense(50_00, book)
            record.goalID = goal.id
            book.goals = [goal]
            book.records = [record]
        }
        var a = Device(book: base), b = Device(book: base)
        func delete(_ book: inout Book) { let old = book; book.records = []; book.settle(changesFrom: old, now: Self.time(12)) }
        a.edit(10, delete)
        b.edit(11, delete)
        #expect(a.book.goals[0].saved == 100_00)
        #expect(meet(base, a.book, b.book).goals[0].saved == 100_00)
    }

    @Test func anAutomaticPaymentDoesNotUndoAnEdit() {
        let base = start { book in
            book.planned = [PlannedPayment(name: "Аренда", amount: 100_00, accountID: book.accounts[0].id, startDate: Self.time(5), autoConfirm: true)]
        }
        var a = Device(book: base), b = Device(book: base)
        a.edit(4) { $0.planned[0].amount = 120_00 }
        b.edit(10) { $0.runAutoConfirm(now: Self.time(10)) }
        let book = meet(base, a.book, b.book)
        #expect(book.planned[0].amount == 120_00)
        #expect(book.planned[0].handled == 1)
        #expect(book.records.count == 1)
    }

    @Test func onePaymentRecordedOnBothDevicesIsOneRecord() {
        let base = start { book in
            book.planned = [PlannedPayment(name: "Аренда", amount: 100_00, accountID: book.accounts[0].id, startDate: Self.time(5))]
        }
        let id = base.planned[0].id
        var a = Device(book: base), b = Device(book: base)
        a.edit(10) { $0.confirm(id, now: Self.time(10)) }
        b.edit(11) { $0.confirm(id, now: Self.time(11)) }
        let book = meet(base, a.book, b.book)
        #expect(book.records.count == 1)
        #expect(book.planned[0].handled == 1)
    }

    @Test func newDatesKeepWhatTheOtherDeviceRecorded() {
        let day = AppCalendar.current.startOfDay(for: Self.time(0))
        let base = start { book in
            book.planned = [PlannedPayment(name: "Вода", amount: 1_00, accountID: book.accounts[0].id, startDate: day, repeatUnit: .day)]
        }
        var a = Device(book: base), b = Device(book: base)
        a.edit(10) { $0.planned[0].repeatEvery = 2 }
        b.edit(11) { book in for _ in 0..<4 { book.confirm(book.planned[0].id, now: Self.time(11)) } }
        let book = meet(base, a.book, b.book)
        #expect(book.planned[0].repeatEvery == 2)
        // Days 0–3 are recorded, so the next one is day 4: occurrence number 2 of "every second day".
        #expect(book.planned[0].handled == 2)
    }

    @Test func extraLoanPaymentsFromTwoDevicesAreKept() {
        let base = start { book in
            book.loans = [Loan(name: "Кредит", principal: 1200_00, annualRate: 0, termMonths: 12, start: Self.time(0), firstPayment: Self.time(0),
                               accountID: book.accounts[0].id)]
        }
        var a = Device(book: base), b = Device(book: base)
        a.edit(10) { $0.loans![0].extras.append(LoanExtraPayment(date: Self.time(10), amount: 100_00, afterPayments: 0)) }
        b.edit(11) { $0.loans![0].extras.append(LoanExtraPayment(date: Self.time(11), amount: 50_00, afterPayments: 0)); $0.loans![0].handled = 1 }
        let loan = meet(base, a.book, b.book).loans![0]
        #expect(loan.extras.map(\.amount).sorted() == [50_00, 100_00])
        #expect(loan.handled == 1)
    }

    @Test func repaymentsMadeApartCloseTheDebt() {
        let base = start { book in
            book.debts = [Debt(direction: .lent, person: "Али", accountID: book.accounts[0].id, amount: 100_00, date: Self.time(0))]
        }
        func pay(_ book: inout Book) {
            book.records.append(Record(type: .income, amount: 50_00, accountID: book.accounts[0].id, date: Self.time(10), debtID: book.debts[0].id))
        }
        var a = Device(book: base), b = Device(book: base)
        a.edit(10, pay)
        b.edit(11, pay)
        #expect(meet(base, a.book, b.book).debts[0].state == .closed)
    }

    // MARK: Shopping

    @Test func aShoppingListFilledAndTickedApart() {
        let milk = ShoppingItem(name: "Молоко"), bread = ShoppingItem(name: "Хлеб")
        let base = start { $0.shopping = [ShoppingList(name: "Дом", items: [milk, bread], bought: ["молоко": 2])] }
        let list = base.shopping![0].id
        var a = Device(book: base), b = Device(book: base)
        a.edit(10) { $0 = $0.updatingShopping(list) { $0.toggled(milk.id).recorded().adding("Сыр") } }
        b.edit(11) { $0 = $0.updatingShopping(list) { $0.toggled(milk.id).adding("сыр").adding("Чай") } }
        let merged = meet(base, a.book, b.book).shopping![0]
        #expect(merged.items.map { $0.name.lowercased() }.sorted() == ["сыр", "хлеб", "чай"])
        #expect(merged.bought["молоко"] == 3)
    }

    // MARK: Base currency

    @Test func aNewBaseCurrencyOnOneDeviceKeepsTheOthersEdits() {
        let base = start { book in
            book.goals = [Goal(name: "Отпуск", target: 1000_00)]
            book.budgets = [Budget(name: "Еда", amount: 500_00), Budget(name: "Дом", amount: 300_00)]
            book.records = [expense(100_00, book)]
        }
        var a = Device(book: base), b = Device(book: base)
        a.edit(10) { $0.changeBaseCurrency(to: "USD") }
        b.edit(9) { $0.budgets[0].amount = 700_00; $0.records.append(expense(20_00, base)) }
        let book = meet(base, a.book, b.book)
        #expect(book.baseCurrency == "USD")
        #expect(book.budgets.map(\.amount) == [70_00, 30_00])
        #expect(book.goals[0].target == 100_00)
        #expect(book.records.map(book.inBase).sorted() == [2_00, 10_00])
        #expect(book.rate("TJS") == Decimal(string: "0.1"))
    }

    // MARK: The first exchange, wipes, lost files

    @Test func aFreshPhoneTakesTheCloudAsItIs() {
        let cloud = start { $0.records = [expense(5_00, $0)] }
        var phone = Device(book: Book())
        phone.edit(50) { $0 = DefaultData.book(base: "USD") }
        #expect(Book.merged(base: nil, local: phone.book, remote: cloud) == cloud)
        #expect(Book.merged(base: nil, local: Book(), remote: cloud) == cloud)
    }

    @Test func twoUsedPhonesMeetingForTheFirstTime() {
        var a = Device(book: start { $0.records = [expense(5_00, $0)]; $0.categories[0].name = "Еда" })
        var b = Device(book: Book())
        b.edit(50) { $0 = DefaultData.book(base: "TJS") }
        b.edit(51) { $0.records = [Record(type: .expense, amount: 3_00, accountID: $0.accounts[0].id, date: Self.time(51))] }
        // An old wipe on one of them must not touch what the other brings.
        a.book.deleted = [.everything(Self.time(500))]
        let book = meet(nil, a.book, b.book)
        #expect(book.records.count == 2)
        #expect(book.accounts.count == 3)
        #expect(book.categories.count == DefaultData.categories().count)
        #expect(book.categories.contains { $0.name == "Еда" })
        #expect(book.deleted?.contains { $0.kind == "everything" } != true || book.records.count == 2)
    }

    @Test func aWipeReachesTheOtherDeviceButSparesLaterRecords() {
        let base = start { $0.records = [expense(5_00, $0)] }
        var wiped = Book()
        wiped.deleted = [.everything(Self.time(10))]
        #expect(Book.merged(base: base, local: base, remote: wiped) == wiped)
        #expect(Book.merged(base: base, local: wiped, remote: base) == wiped)

        var other = Device(book: base)
        other.edit(20) { $0.records.append(expense(7_00, base)) }
        let book = meet(base, wiped, other.book)
        #expect(book.records.map(\.amount) == [7_00])
        #expect(book.isSetUp)
        #expect(book.account(book.records[0].accountID) != nil)

        var earlier = Device(book: base)
        earlier.edit(5) { $0.records.append(expense(7_00, base)) }
        #expect(!meet(base, wiped, earlier.book).isSetUp)
    }

    @Test func aLostFileDoesNotEmptyTheCloud() {
        let base = start { $0.records = [expense(5_00, $0)] }
        #expect(Book.merged(base: base, local: Book(), remote: base) == base)
        // The file went back in time without any mark of a deletion.
        var old = base, cloud = Device(book: base)
        old.records = []
        cloud.edit(10) { $0.records.append(expense(6_00, base)) }
        #expect(Book.merged(base: base, local: old, remote: cloud.book).records.count == 2)
    }

    // MARK: Many random edits

    /// Three devices edit at random and exchange through one cloud, always merging before they write.
    /// In the end all hold the same book, and no record anyone made and nobody deleted is missing.
    @Test(arguments: 0..<12) func randomEditsConverge(seed: Int) {
        var random = Seeded(state: UInt64(seed) &* 7919 &+ 1)
        var cloud = start { book in
            book.goals = [Goal(name: "Цель", target: 1000_00)]
            book.records = (0..<20).map { expense(Minor($0 + 1) * 100, book) }
        }
        var devices = Array(repeating: (device: Device(book: cloud), base: cloud), count: 3)
        var made = Set(cloud.records.map(\.id)), gone = Set<UUID>(), put: Minor = 0
        for step in 2..<200 {
            let who = Int.random(in: 0..<3, using: &random)
            switch Int.random(in: 0..<6, using: &random) {
            case 0:
                let record = expense(Minor.random(in: 1...900_00, using: &random), devices[who].device.book, minute: step)
                made.insert(record.id)
                devices[who].device.edit(step) { $0.records.append(record) }
            case 1:
                devices[who].device.edit(step) { book in
                    guard let index = book.records.indices.randomElement(using: &random) else { return }
                    book.records[index].amount += 1
                }
            case 2:
                devices[who].device.edit(step) { book in
                    guard let index = book.records.indices.randomElement(using: &random) else { return }
                    gone.insert(book.records.remove(at: index).id)
                }
            case 3:
                put += 1_00
                devices[who].device.edit(step) { $0.goals[0].saved += 1_00; $0.goals[0].recordDeposit(now: Self.time(step)) }
            default:
                let merged = Book.merged(base: devices[who].base, local: devices[who].device.book, remote: cloud, now: Self.time(step))
                devices[who] = (Device(book: merged), merged)
                cloud = merged
            }
        }
        for who in [0, 1, 2, 0, 1, 2] {
            let merged = Book.merged(base: devices[who].base, local: devices[who].device.book, remote: cloud, now: Self.time(300))
            devices[who] = (Device(book: merged), merged)
            cloud = merged
        }
        #expect(devices.allSatisfy { $0.device.book == cloud })
        #expect(made.subtracting(gone).isSubset(of: Set(cloud.records.map(\.id))))
        #expect(cloud.goals[0].saved == put)
    }

    @Test func aBigBookMergesQuickly() {
        let base = start { book in book.records = (0..<20_000).map { expense(Minor($0 + 1), book) } }
        var a = Device(book: base), b = Device(book: base)
        a.edit(10) { $0.records.append(expense(5_00, base)) }
        b.edit(11) { $0.records[5].amount = 1 }
        let began = Date.now
        let book = Book.merged(base: base, local: a.book, remote: b.book)
        #expect(book.records.count == 20_001)
        #expect(Date.now.timeIntervalSince(began) < 3)
    }
}

/// The same "random" numbers in every run.
private struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
