import Foundation
import Testing
@testable import Hamyon

/// What the second audit of December 2026 found, one test for each.
@MainActor @Suite(.serialized)
struct AuditCodeTests {
    private func date(_ text: String, hour: Int = 12) -> Date {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        return AppCalendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: hour))!
    }

    /// Base TJS, a cash account with 1000 and a USD card (rate 10), one category; no history.
    private func sample() -> (book: Book, cash: UUID, card: UUID, food: UUID) {
        var book = Book()
        book.isSetUp = true
        book.currencies = [Currency(code: "TJS", rate: 1), Currency(code: "USD", rate: 10)]
        let cash = Account(name: "Наличные", currency: "TJS", initialBalance: 1_000_00)
        let card = Account(name: "Карта", kind: .card, currency: "USD", initialBalance: 0)
        book.accounts = [cash, card]
        let food = Category(name: "Продукты", icon: "cart", color: 0)
        book.categories = [food]
        return (book, cash.id, card.id, food.id)
    }

    private func temporaryFolder() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }

    // MARK: Saving and sync

    @Test func aFailedWriteIsKnownAndRepeated() throws {
        let folder = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("hamyon.json")
        let store = Store(fileURL: file)
        #expect(store.flush())
        store.update { $0 = sample().book }
        #expect(!store.flush())
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #expect(store.flush())
        #expect(try Store.decode(Data(contentsOf: file)).accounts.count == 2)
    }

    private actor OneFile: CloudDrive {
        var file: Data?
        var tag: String?
        var signedOut = 0
        func account() async throws -> String { "me" }
        func read(since known: String?) async throws -> CloudContent {
            guard let file, let tag else { return .empty }
            return tag == known ? .unchanged : .book(file, tag: tag)
        }
        func write(_ data: Data, replacing known: String?) async throws -> String {
            guard tag == known else { throw CloudProblem.changed }
            file = data
            let new = UUID().uuidString
            tag = new
            return new
        }
        func photo(_ name: String) async throws -> Data? { nil }
        func putPhoto(_ name: String, from file: URL) async throws {}
        func removePhotos(_ names: [String]) async throws {}
        func removeBook() async throws { file = nil; tag = nil }
        func signIn(_ browser: SignInBrowser) async throws {}
        func signOut() async { signedOut += 1 }
        func person() async -> CloudPerson? { nil }
    }

    /// The disk is full on the second device: after a restart its older book must not undo what the first one did.
    @Test func whatCouldNotBeSavedIsNotRemembered() async throws {
        let cloud = OneFile(), folder = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = Store(fileURL: nil, book: sample().book), firstSync = CloudSync()
        firstSync.start(first, drives: [.google: cloud], folder: nil, defaults: nil)
        await firstSync.signIn(.google)

        let memory = folder.appendingPathComponent("Sync")
        let old = first.book
        let second = Store(fileURL: folder.appendingPathComponent("missing/hamyon.json"), book: old), secondSync = CloudSync()
        secondSync.start(second, drives: [.google: cloud], folder: memory, defaults: nil)
        await secondSync.signIn(.google)
        first.save(Record(type: .expense, amount: 5_00, accountID: old.accounts[0].id, date: .now))
        await firstSync.sync()
        second.update { $0.accounts[0].name = "Кошелёк" }
        await secondSync.sync()
        #expect(secondSync.problem != nil)

        let again = Store(fileURL: nil, book: old), againSync = CloudSync()
        againSync.start(again, drives: [.google: cloud], folder: memory, defaults: nil)
        await againSync.signIn(.google)
        #expect(again.book.records.map(\.amount) == [5_00])
        await firstSync.sync()
        #expect(first.book.records.map(\.amount) == [5_00])
    }

    /// The key of Google outlives the app in the keychain: signing in must ask, not take the old account.
    @Test func signingInStartsAnew() async {
        let cloud = OneFile(), sync = CloudSync()
        sync.start(Store(fileURL: nil, book: sample().book), drives: [.google: cloud], folder: nil, defaults: nil)
        await sync.signIn(.google)
        #expect(await cloud.signedOut == 1)
        #expect(sync.current == .google)
    }

    @Test func anUntouchedBookIsKnownInAnyLanguage() {
        let before = Language.shared.current
        defer { Language.shared.use(before) }
        Language.shared.use(.en)
        let english = DefaultData.book(base: "TJS")
        Language.shared.use(.ru)
        #expect(english.isUntouched)
        var renamed = DefaultData.book(base: "TJS")
        #expect(renamed.isUntouched)
        renamed.categories[0].name = "Моё"
        #expect(!renamed.isUntouched)
    }

    @Test func aPaymentRecordedWhileItsFormWasOpenStaysRecorded() {
        let (book, cash, _, food) = sample()
        let store = Store(fileURL: nil, book: book)
        var payment = PlannedPayment(name: "Связь", amount: 10_00, accountID: cash, categoryID: food,
                                     startDate: .now.addingTimeInterval(-86_400))
        payment.autoConfirm = true
        store.save(payment)
        var form = payment
        store.runDuePayments()
        #expect(store.book.records.count == 1)
        form.note = "новая заметка"
        store.save(form)
        store.runDuePayments()
        #expect(store.book.records.count == 1)
        #expect(store.book.planned[0].note == "новая заметка")
    }

    // MARK: Forecast

    @Test func monthlyBudgetsAreSetAsideForEveryMonthOfThePeriod() {
        var (book, cash, _, food) = sample()
        book.budgets = [Budget(name: "Еда", amount: 300_00, categoryIDs: [food])]
        let now = date("2026-10-10")
        let year = DateRange(start: date("2026-01-01", hour: 0), end: date("2027-01-01", hour: 0))
        #expect(book.forecast(to: year, now: now)?.budgets == -900_00)
        // Half of November is half of its limit.
        #expect(book.forecast(to: DateRange(start: now, end: date("2026-11-16", hour: 0)), now: now)?.budgets == -450_00)
        // A payment inside the budget is not counted twice in the later months either.
        book.planned = [PlannedPayment(name: "Рынок", amount: 100_00, accountID: cash, categoryID: food, startDate: date("2026-10-20"))]
        let forecast = book.forecast(to: year, now: now)
        #expect(forecast?.budgets == -900_00)
        #expect(forecast?.remainder == 100_00)
    }

    @Test func aPeriodAheadCountsTheDaysBeforeItToo() {
        var (book, cash, _, food) = sample()
        let now = date("2026-10-11")
        book.records = (1...10).map { Record(type: .expense, amount: 10_00, accountID: cash, categoryID: food, date: date("2026-10-\($0)")) }
        let ahead = DateRange(start: date("2026-11-01", hour: 0), end: date("2026-12-01", hour: 0))
        let forecast = book.forecast(to: ahead, now: now)
        #expect(forecast?.daysLeft == 51)
        #expect(forecast?.usual == -510_00)
    }

    @Test func aPlannedTransferOutOfTheStatisticsLowersTheForecast() {
        var (book, cash, card, _) = sample()
        book.accounts[1].excludedFromStats = true
        let now = date("2026-10-11")
        book.planned = [PlannedPayment(name: "В копилку", type: .transfer, amount: 200_00, accountID: cash, toAccountID: card, startDate: date("2026-10-20"))]
        let month = Period(mode: .month, anchor: now).range
        #expect(book.forecast(to: month, now: now)?.end == 800_00)
        book.accounts[1].excludedFromStats = false
        #expect(book.forecast(to: month, now: now)?.end == 1_000_00)
    }

    @Test func aLongOwnPeriodIsShownByMonths() {
        var (book, cash, _, food) = sample()
        book.records = [Record(type: .expense, amount: 7_00, accountID: cash, categoryID: food, date: date("2026-12-20"))]
        let points = book.cashFlow(in: .custom(from: date("2025-01-15"), to: date("2026-12-31")))
        #expect(points.count == 24)
        #expect(points.last?.expense == 7_00)
        #expect(book.cashFlow(in: .custom(from: date("2026-12-01"), to: date("2026-12-31"))).count == 31)
    }

    // MARK: Debts and loans

    @Test func aRepaymentKeepsItsRate() {
        var (book, cash, card, _) = sample()
        book.debts = [Debt(direction: .lent, person: "Али", accountID: cash, amount: 1_000_00, date: .now)]
        var record = Record(type: .income, amount: 50_00, accountID: card, date: .now)
        record.debtID = book.debts[0].id
        record.rate = 10
        book.records = [record]
        #expect(book.remaining(book.debts[0]) == 500_00)
        book.currencies[1].rate = 20
        #expect(book.remaining(book.debts[0]) == 500_00)
    }

    @Test func anExtraPaymentCountsAtOnceWhenAnotherIsOverdue() {
        let (book, cash, _, _) = sample()
        let store = Store(fileURL: nil, book: book)
        let loan = Loan(name: "Кредит", principal: 12_000_00, annualRate: 0, termMonths: 12, start: .now.addingTimeInterval(-40 * 86_400),
                        firstPayment: .now.addingTimeInterval(-5 * 86_400), accountID: cash)
        store.save(loan)
        store.addExtraPayment(to: loan.id, amount: 2_000_00, date: .now)
        #expect(store.book.summary(of: store.book.allLoans[0]).remaining == 10_000_00)
    }

    // MARK: Alerts, export, widgets

    @Test func nextMonthsBudgetAlertIsAnotherOne() {
        var (book, cash, _, food) = sample()
        book.budgets = [Budget(name: "Еда", amount: 100_00, categoryIDs: [food])]
        func alert(_ day: String) -> String? {
            var after = book
            after.records.append(Record(type: .expense, amount: 150_00, accountID: cash, categoryID: food, date: date(day)))
            return Reminders.budgetAlerts(before: book, after: after, now: date(day)).first?.id
        }
        #expect(alert("2026-10-05") == alert("2026-10-20"))
        #expect(alert("2026-10-05") != alert("2026-11-05"))
    }

    @Test func theExportTellsWhatArrived() {
        var (book, cash, card, _) = sample()
        var record = Record(type: .transfer, amount: 100_00, accountID: cash, date: .now)
        record.toAccountID = card
        record.toAmount = 9_50
        book.records = [record]
        #expect(CSVExport.records(book).split(separator: "\n")[1].hasSuffix(";\"9,5\";USD") || CSVExport.records(book).split(separator: "\n")[1].hasSuffix(";\"9,50\";USD"))
    }

    @Test func aWidgetTurnsTheDayByItself() {
        let today = date("2026-10-30", hour: 0)
        var snapshot = WidgetSnapshot(isSetUp: true)
        snapshot.day = today
        snapshot.zero = "0"
        snapshot.spentToday = "5"
        snapshot.spentMonth = "50"
        snapshot.payments = [.init(name: "Связь", when: "завтра", amount: "1", overdue: false, income: false, day: date("2026-10-31", hour: 0), dayName: "сб, 31 октября")]
        #expect(snapshot.on(date("2026-10-30")) == snapshot)
        let next = snapshot.on(date("2026-10-31"))
        #expect(next.spentToday == "0" && next.spentMonth == "50")
        #expect(next.payments[0].when == "сегодня" && !next.payments[0].overdue)
        let later = snapshot.on(date("2026-11-01"))
        #expect(later.spentMonth == "0" && later.payments[0].overdue)
    }
}
