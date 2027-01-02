import Foundation
import Observation

/// Holds the book, saves it to a JSON file after every change, and offers the edits the screens need.
@Observable
final class Store {
    /// What the screens show and edit: the user's book, or the demo one while it is open.
    private(set) var book: Book
    /// The user's book while the demo one is shown. It stays in its file; the demo book has a file of its own.
    private var aside: Book?
    /// Shown once when the saved file could not be read; the broken file is kept beside the new one.
    var loadProblem: String?
    /// Told about every saved change, old book first (reminders listen here).
    @ObservationIgnored var onChange: ((Book, Book) -> Void)?
    /// Told that the book is not the same any more (sync listens here).
    @ObservationIgnored var onEdit: (() -> Void)?

    /// Set when the saved file exists but must not be touched: it could not be opened, or a newer Hamyon wrote it.
    /// Nothing is saved while this is set, so the file stays exactly as it is.
    private(set) var blockedReason: String?

    private let fileURL: URL?
    @ObservationIgnored private let writer = BookWriter()
    @ObservationIgnored private let demoWriter = BookWriter()

    /// Results of long calculations over all records (the forecast, the balance line), kept until the book changes
    /// or the hour turns, so a screen that is drawn again does not count them again.
    @ObservationIgnored private var memo: [String: Any] = [:]

    func cached<T>(_ key: String, _ make: (Book) -> T) -> T {
        let full = "\(key)|\(Int(Date.now.timeIntervalSince1970 / 3600))"
        // Two steps: a missing value cast straight to an optional `T` counts as a found nil.
        if let stored = memo[full], let hit = stored as? T { return hit }
        let value = make(book)
        memo[full] = value
        return value
    }

    nonisolated enum StoreError: LocalizedError {
        case newerVersion(Int)

        var errorDescription: String? {
            switch self {
            case .newerVersion: tr("Эти данные сохранены более новой версией Hamyon. Обновите приложение, чтобы открыть их.")
            }
        }
    }

    /// `fileURL` nil keeps everything in memory (previews and tests).
    init(fileURL: URL? = Store.defaultURL, book: Book? = nil) {
        self.fileURL = fileURL
        if let book {
            self.book = book
            return
        }
        guard let fileURL, FileManager.default.fileExists(atPath: fileURL.path) else {
            self.book = Book()
            return
        }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            // The file is there but cannot be read right now: leave it alone rather than start over on top of it.
            self.book = Book()
            blockedReason = tr("Не удалось открыть сохранённые данные: \(error.localizedDescription) Закройте Hamyon и откройте снова.")
            return
        }
        do {
            self.book = try Store.decode(data)
            if self.book.isSetUp { makeSnapshot(daily: true); reopenDemo() }
        } catch let error as StoreError {
            self.book = Book()
            blockedReason = error.localizedDescription
        } catch {
            let stamp = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false))
                .replacingOccurrences(of: ":", with: "-")
            let aside = fileURL.deletingLastPathComponent().appendingPathComponent("hamyon.corrupt-\(stamp).json")
            self.book = Book()
            do {
                try FileManager.default.moveItem(at: fileURL, to: aside)
                loadProblem = tr("Не удалось прочитать сохранённые данные. Файл отложен как \(aside.lastPathComponent). Последние копии есть в «Настройки → Данные».")
            } catch {
                blockedReason = tr("Не удалось прочитать сохранённые данные, и отложить файл тоже не вышло. Закройте Hamyon и откройте снова.")
            }
        }
    }

    static var defaultURL: URL? {
        guard let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let directory = folder.appendingPathComponent("Hamyon", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("hamyon.json")
    }

    /// Where sync remembers what it last exchanged.
    static var syncFolder: URL? { defaultURL?.deletingLastPathComponent().appendingPathComponent("Sync", isDirectory: true) }

    nonisolated static func encode(_ book: Book) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(book)
    }

    static func decode(_ data: Data) throws -> Book {
        var book = try read(data)
        book.migrate()
        return book
    }

    /// The book exactly as it is written, before an older format is brought up to date. Works away from the screen.
    nonisolated static func read(_ data: Data) throws -> Book {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        // A file from a newer build may hold things this one cannot read: say so instead of calling it broken.
        struct Header: Decodable { var version: Int? }
        if let version = (try? decoder.decode(Header.self, from: data))?.version, version > Book.currentVersion {
            throw StoreError.newerVersion(version)
        }
        return try decoder.decode(Book.self, from: data)
    }

    /// Every change goes through here so it is saved once.
    /// `tracked: false` skips the change times and the deletion trace (a full wipe leaves one mark instead).
    func update(tracked: Bool = true, _ change: (inout Book) -> Void) {
        var copy = book
        change(&copy)
        guard copy != book else { return }
        if tracked { copy.track(changesFrom: book) }
        let old = book
        book = copy
        memo.removeAll()
        // The demo book is nobody's data: no reminders, no cloud.
        if showsDemo { saveDemo(); return }
        save()
        onChange?(old, copy)
        onEdit?()
    }

    /// Changes the user's book while the demo one is shown.
    private func updateAside(tracked: Bool = true, _ change: (inout Book) -> Void) {
        guard let old = aside else { return }
        var copy = old
        change(&copy)
        guard copy != old else { return }
        if tracked { copy.track(changesFrom: old) }
        aside = copy
        save()
        // Wiped on another device: the app begins anew here too.
        if !copy.isSetUp { removeDemo() }
        onChange?(old, copy)
        onEdit?()
    }

    /// For changes that concern the user's book even while the demo one is shown.
    func updateBoth(_ change: (inout Book) -> Void) {
        update(change)
        updateAside(change)
    }

    /// Takes the book merged with another device's: its times and deletion marks are already right.
    func adopt(_ merged: Book) {
        if showsDemo { updateAside(tracked: false) { $0 = merged } } else { update(tracked: false) { $0 = merged } }
    }

    /// The balance counts records up to the end of today, so a new day changes it without any edit:
    /// drops the kept results and has the screens drawn again.
    func dayChanged() {
        memo.removeAll()
        withMutation(keyPath: \.book) {}
    }

    private func save() {
        guard let fileURL, blockedReason == nil else { return }
        writer.write(ownBook, to: fileURL) { [weak self] problem in
            Task { @MainActor [weak self] in self?.loadProblem = tr("Не удалось сохранить данные: \(problem)") }
        }
    }

    /// Waits until the last change is in the file. Called when the app is left and before the file is read.
    /// False when it could not be written, even at a second try (the disk is full).
    @discardableResult
    func flush() -> Bool {
        _ = demoWriter.finish()
        if writer.finish() { return true }
        save()
        return writer.finish()
    }

    // MARK: Setup and backup

    func setUp(base: String) {
        update { $0 = DefaultData.book(base: base) }
    }

    func backupData() throws -> Data { try Store.encode(ownBook) }

    func restore(from data: Data) throws {
        let restored = try Store.decode(data)
        removeDemo()
        makeSnapshot(daily: false)
        update { $0 = restored }
    }

    /// Wipes everything; the app goes back to its first-run setup.
    func eraseAll() {
        removeDemo()
        let photos = book.records.flatMap(\.photoNames)
        makeSnapshot(daily: false)
        update(tracked: false) { $0 = Book(); $0.deleted = [.everything(.now)] }
        PhotoStore.delete(photos)
        // After a wipe the welcome pages are shown again, from the first one.
        UserDefaults.standard.set(false, forKey: "introSeen")
        Guide.shared.reset()
    }

    /// Deletes the records dated in the month of `month`. Accounts and everything else stay.
    @discardableResult
    func eraseRecords(inMonthOf month: Date) -> Int {
        let range = AppCalendar.current.dateInterval(of: .month, for: month)
        guard let range else { return 0 }
        let before = book.records.count
        makeSnapshot(daily: false)
        let photos = book.records.filter { range.contains($0.date) }.flatMap(\.photoNames)
        update { book in
            let old = book
            book.records.removeAll { range.contains($0.date) }
            book.settle(changesFrom: old)
        }
        PhotoStore.delete(photos)
        return before - book.records.count
    }

    // MARK: Demo data

    var showsDemo: Bool { aside != nil }

    /// The user's own book, whatever is shown. Sync, reminders, widgets and backups take this one.
    var ownBook: Book { aside ?? book }

    private var demoURL: URL? { fileURL?.deletingLastPathComponent().appendingPathComponent("hamyon.demo.json") }

    /// Puts the user's book aside and shows made-up data instead.
    func showDemo() {
        guard !showsDemo, book.isSetUp, blockedReason == nil else { return }
        let demo = DemoData.book(base: book.baseCurrency)
        aside = book
        book = demo
        memo.removeAll()
        saveDemo()
    }

    /// Back to the user's book. What was written among the demo data goes with them.
    func removeDemo() {
        guard let own = aside else { return }
        let photos = Set(book.records.flatMap(\.photoNames)).subtracting(own.records.flatMap(\.photoNames))
        book = own
        aside = nil
        memo.removeAll()
        _ = demoWriter.finish()
        if let demoURL { try? FileManager.default.removeItem(at: demoURL) }
        PhotoStore.delete(Array(photos))
    }

    /// The demo data were open when the app was closed.
    private func reopenDemo() {
        guard let demoURL, let data = try? Data(contentsOf: demoURL) else { return }
        guard let demo = try? Store.decode(data), demo.isSetUp else {
            try? FileManager.default.removeItem(at: demoURL)
            return
        }
        aside = book
        book = demo
    }

    private func saveDemo() {
        guard let demoURL else { return }
        demoWriter.write(book, to: demoURL) { [weak self] problem in
            Task { @MainActor [weak self] in self?.loadProblem = tr("Не удалось сохранить данные: \(problem)") }
        }
    }

    // MARK: Safety snapshots

    struct Snapshot: Identifiable, Equatable {
        let url: URL
        let date: Date
        let bytes: Int
        var id: URL { url }
    }

    /// How many safety copies are kept; the oldest go first.
    static let snapshotLimit = 10

    private var snapshotsFolder: URL? {
        fileURL?.deletingLastPathComponent().appendingPathComponent("Snapshots", isDirectory: true)
    }

    /// The safety copies, newest first.
    func snapshots() -> [Snapshot] {
        guard let folder = snapshotsFolder else { return [] }
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey, .fileSizeKey])) ?? []
        return files.filter { $0.pathExtension == "json" }.map { url in
            let values = try? url.resourceValues(forKeys: [.creationDateKey, .fileSizeKey])
            return Snapshot(url: url, date: values?.creationDate ?? .distantPast, bytes: values?.fileSize ?? 0)
        }
        .sorted { ($0.date, $0.url.lastPathComponent) > ($1.date, $1.url.lastPathComponent) }
    }

    /// Copies the saved file aside. `daily` makes at most one copy a day (at launch);
    /// otherwise a copy is made right now, before something that cannot be undone.
    @discardableResult
    func makeSnapshot(daily: Bool, now: Date = .now) -> URL? {
        flush()
        guard let fileURL, let folder = snapshotsFolder, blockedReason == nil,
              let data = try? Data(contentsOf: fileURL) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = daily ? "yyyy-MM-dd" : "yyyy-MM-dd-HHmmss"
        let target = folder.appendingPathComponent("hamyon-\(formatter.string(from: now)).json")
        if FileManager.default.fileExists(atPath: target.path) { return daily ? nil : target }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: target, options: .atomic)
        } catch {
            return nil
        }
        for old in snapshots().dropFirst(Store.snapshotLimit) { try? FileManager.default.removeItem(at: old.url) }
        return target
    }

    /// Removes photo files no record uses (left by cancelled forms or by deleted accounts).
    func sweepPhotos() {
        guard loadProblem == nil, book.isSetUp else { return }
        PhotoStore.sweep(keeping: Set((book.records + ownBook.records).flatMap(\.photoNames)))
    }

    /// Removes every photo file and the references to them from records.
    func deleteAllPhotos() {
        updateBoth { book in
            for index in book.records.indices { book.records[index].photos = nil }
        }
        PhotoStore.delete((try? FileManager.default.contentsOfDirectory(atPath: PhotoStore.directory.path)) ?? [])
    }

    func runDuePayments(now: Date = .now) {
        updateBoth { $0.runAutoConfirm(now: now) }
    }
}

/// Turns the book into its file away from the screen, one write after another. Changes that come while a write
/// is running wait together and only the newest of them is written.
nonisolated private final class BookWriter: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.azizov.hamyon.save", qos: .userInitiated)
    private let lock = NSLock()
    private var waiting: Book?
    /// The last write did not work: the file is older than the book.
    private var isBehind = false

    func write(_ book: Book, to url: URL, failed: @escaping @Sendable (String) -> Void) {
        lock.withLock { waiting = book }
        queue.async {
            guard let book = self.lock.withLock({ defer { self.waiting = nil }; return self.waiting }) else { return }
            do {
                try Store.encode(book).write(to: url, options: .atomic)
                self.lock.withLock { self.isBehind = false }
            } catch {
                self.lock.withLock { self.isBehind = true }
                failed(error.localizedDescription)
            }
        }
    }

    /// Waits for the writes asked for so far. True when the file holds the last of them.
    func finish() -> Bool {
        queue.sync {}
        return lock.withLock { !isBehind }
    }
}

// MARK: - Edits

extension Store {
    func save(_ account: Account) {
        update { book in
            if let index = book.accounts.firstIndex(where: { $0.id == account.id }) {
                book.accounts[index] = account
            } else {
                var new = account
                new.order = (book.accounts.map(\.order).max() ?? -1) + 1
                book.accounts.append(new)
            }
        }
    }

    /// A new account with money on it, see `Book.open`.
    func open(_ account: Account, holding amount: Minor, money: OpeningMoney) {
        update { $0.open(account, holding: amount, money: money) }
    }

    /// Saves the account together with the balance the user counted on it, see `Book.setBalance`.
    func save(_ account: Account, balance: Minor, recorded: Bool) {
        update { book in
            guard let index = book.accounts.firstIndex(where: { $0.id == account.id }) else { return }
            book.accounts[index] = account
            book.setBalance(of: account.id, to: balance, recorded: recorded)
        }
    }

    /// Removes an account and everything that only makes sense with it. The last account stays.
    func delete(account id: UUID) {
        guard book.accounts.count > 1 else { return }
        makeSnapshot(daily: false)
        update { book in
            let name = book.account(id)?.name ?? tr("счёт")
            book.accounts.removeAll { $0.id == id }
            // A transfer to or from another account really moved that account's money:
            // it stays there as plain income or expense, so that account's balance does not change.
            for index in book.records.indices where book.records[index].type == .transfer {
                var record = book.records[index]
                if record.accountID == id, let other = record.toAccountID, other != id {
                    record.type = .income
                    record.amount = record.toAmount ?? record.amount
                    record.accountID = other
                    record.rate = nil
                    if record.note.isEmpty { record.note = tr("Перевод со счёта «\(name)»") }
                } else if record.toAccountID == id, record.accountID != id {
                    record.type = .expense
                    if record.note.isEmpty { record.note = tr("Перевод на счёт «\(name)»") }
                } else {
                    continue
                }
                record.toAccountID = nil
                record.toAmount = nil
                book.records[index] = record
            }
            book.records.removeAll { $0.accountID == id || $0.toAccountID == id }
            book.planned.removeAll { $0.accountID == id || $0.toAccountID == id }
            book.debts.removeAll { $0.accountID == id }
            book.loans?.removeAll { $0.accountID == id }
            if book.loans?.isEmpty == true { book.loans = nil }
            book.removeFromBudgets([id])
            for index in book.templates.indices {
                if book.templates[index].accountID == id { book.templates[index].accountID = nil }
                if book.templates[index].toAccountID == id { book.templates[index].toAccountID = nil }
            }
        }
    }

    func moveAccounts(_ ordered: [UUID]) {
        update { book in
            for (position, id) in ordered.enumerated() {
                if let index = book.accounts.firstIndex(where: { $0.id == id }) { book.accounts[index].order = position }
            }
        }
    }

    func save(_ record: Record) {
        update { book in
            let old = book
            var record = record
            record.labelIDs = Array(record.labelIDs.prefix(Record.maxLabels))
            if record.type != .transfer { record.toAccountID = nil; record.toAmount = nil }
            if record.type == .transfer { record.categoryID = nil }
            if record.type == .transfer || record.originalCurrency == book.currency(of: record.accountID) {
                record.originalAmount = nil
                record.originalCurrency = nil
            }
            if let index = book.records.firstIndex(where: { $0.id == record.id }) {
                book.records[index] = record
            } else {
                book.records.append(record)
            }
            book.settle(changesFrom: old)
        }
    }

    func delete(record id: UUID) {
        let photos = book.records.first { $0.id == id }?.photoNames ?? []
        update { book in
            let old = book
            book.records.removeAll { $0.id == id }
            book.settle(changesFrom: old)
        }
        PhotoStore.delete(photos)
    }

    /// A copy dated now, as a new record of its own: at today's rate, and not a second payment of the same debt, loan or goal.
    @discardableResult
    func duplicate(record id: UUID) -> Record? {
        guard var copy = book.records.first(where: { $0.id == id }) else { return nil }
        copy.id = UUID()
        copy.date = .now
        copy.rate = nil
        copy.plannedPaymentID = nil
        copy.debtID = nil
        copy.loanID = nil
        copy.goalID = nil
        // The copy gets files of its own, so deleting one record never takes the other's photos.
        let copies = copy.photoNames.compactMap { PhotoStore.copy($0) }
        copy.photos = copies.isEmpty ? nil : copies
        save(copy)
        return copy
    }

    func save(_ category: Category) {
        update { book in
            if let index = book.categories.firstIndex(where: { $0.id == category.id }) {
                book.categories[index] = category
                // Subcategories follow the parent's kind.
                for child in book.categories.indices where book.categories[child].parentID == category.id {
                    book.categories[child].kind = category.kind
                }
            } else {
                book.categories.append(category)
            }
        }
    }

    /// Records of a removed subcategory move to its parent; records of a removed top category lose their category.
    func delete(category id: UUID) {
        if !book.budgetsOnly(by: book.withChildren(id)).isEmpty { makeSnapshot(daily: false) }
        update { book in
            guard let category = book.category(id) else { return }
            let removed = book.withChildren(id)
            for index in book.records.indices {
                guard let current = book.records[index].categoryID, removed.contains(current) else { continue }
                book.records[index].categoryID = category.parentID
            }
            for index in book.planned.indices where book.planned[index].categoryID.map(removed.contains) ?? false {
                book.planned[index].categoryID = category.parentID
            }
            for index in book.templates.indices where book.templates[index].categoryID.map(removed.contains) ?? false {
                book.templates[index].categoryID = category.parentID
            }
            book.removeFromBudgets(removed)
            book.categories.removeAll { removed.contains($0.id) }
        }
    }

    func save(_ label: RecordLabel) {
        update { book in
            if let index = book.labels.firstIndex(where: { $0.id == label.id }) { book.labels[index] = label } else { book.labels.append(label) }
        }
    }

    func delete(label id: UUID) {
        if !book.budgetsOnly(by: [id]).isEmpty { makeSnapshot(daily: false) }
        update { book in
            book.labels.removeAll { $0.id == id }
            for index in book.records.indices { book.records[index].labelIDs.removeAll { $0 == id } }
            for index in book.planned.indices { book.planned[index].labelIDs.removeAll { $0 == id } }
            for index in book.templates.indices { book.templates[index].labelIDs.removeAll { $0 == id } }
            book.removeFromBudgets([id])
        }
    }

    func save(_ template: RecordTemplate) {
        update { book in
            if let index = book.templates.firstIndex(where: { $0.id == template.id }) { book.templates[index] = template } else { book.templates.append(template) }
        }
    }

    func delete(template id: UUID) {
        update { $0.templates.removeAll { $0.id == id } }
    }

    func save(_ budget: Budget) {
        update { book in
            if let index = book.budgets.firstIndex(where: { $0.id == budget.id }) { book.budgets[index] = budget } else { book.budgets.append(budget) }
        }
    }

    /// Suggested budgets become ordinary monthly ones: an existing budget gets the new limit, others are added.
    func applyBudgets(_ plans: [(existingID: UUID?, name: String, categoryIDs: [UUID], amount: Minor)],
                      removing: Set<UUID> = []) {
        // Removing budgets cannot be undone from the screen, so a safety copy comes first.
        if !removing.isEmpty { makeSnapshot(daily: false) }
        update { book in
            book.budgets.removeAll { removing.contains($0.id) }
            for plan in plans where plan.amount > 0 {
                if let id = plan.existingID, let index = book.budgets.firstIndex(where: { $0.id == id }) {
                    book.budgets[index].amount = plan.amount
                    if BudgetAdvice.isRest(book.budgets[index].name) { book.budgets[index].categoryIDs = plan.categoryIDs }
                } else {
                    book.budgets.append(Budget(name: plan.name, amount: plan.amount, categoryIDs: plan.categoryIDs,
                                               color: book.budgets.count))
                }
            }
        }
    }

    func delete(budget id: UUID) {
        update { $0.budgets.removeAll { $0.id == id } }
    }

    func save(_ payment: PlannedPayment) {
        update { book in
            if let index = book.planned.firstIndex(where: { $0.id == payment.id }) {
                var changed = payment
                // The form holds a copy: a payment recorded by itself while it was open stays recorded.
                changed.handled = book.planned[index].handled
                // A new start date or rhythm: what was already recorded or skipped stays dealt with,
                // so past occurrences do not come due (or get recorded) a second time.
                let old = book.planned[index]
                if old.startDate != payment.startDate || old.repeatUnit != payment.repeatUnit || old.repeatEvery != payment.repeatEvery {
                    changed.handled = 0
                    if old.handled > 0 {
                        let pivot = book.nextDate(of: old) ?? .now
                        changed.handled = book.occurrencesHandled(of: changed, before: pivot)
                    }
                }
                book.planned[index] = changed
            } else {
                book.planned.append(payment)
            }
        }
    }

    func delete(planned id: UUID) {
        update { book in
            book.planned.removeAll { $0.id == id }
            for index in book.records.indices where book.records[index].plannedPaymentID == id {
                book.records[index].plannedPaymentID = nil
            }
        }
    }

    func confirm(planned id: UUID) {
        update { $0.confirm(id) }
        NoticeInbox.shared.dismiss(target: .payment(id))
    }

    func undoLast(planned id: UUID) { update { $0.undoLast(id) } }

    func skip(planned id: UUID) {
        update { $0.skip(id) }
        NoticeInbox.shared.dismiss(target: .payment(id))
    }

    func save(_ goal: Goal) {
        update { book in
            var goal = goal
            goal.recordDeposit()
            // "Reached" means done and taken out; a goal that still holds money is being saved for.
            if goal.state == .reached, goal.saved > 0 { goal.state = .active }
            if let index = book.goals.firstIndex(where: { $0.id == goal.id }) { book.goals[index] = goal } else { book.goals.append(goal) }
        }
    }

    /// Puts money into a goal (positive) or takes it out (negative). With an account, the money really moves:
    /// an expense on it for what goes in, an income for what comes back.
    func addToGoal(_ id: UUID, amount: Minor, accountID: UUID? = nil, now: Date = .now) {
        update { book in
            guard let index = book.goals.firstIndex(where: { $0.id == id }) else { return }
            let before = book.goals[index].saved
            book.goals[index].saved = max(0, before + amount)
            let moved = book.goals[index].saved - before
            book.goals[index].recordDeposit()
            // Money put into a finished goal starts it again.
            if book.goals[index].state == .reached, book.goals[index].saved > 0 { book.goals[index].state = .active }
            book.recordGoalMoney(moved, goal: book.goals[index], accountID: accountID, now: now)
        }
    }

    /// Takes everything out of a goal and marks it reached; with an account, the money goes back to it.
    func completeGoal(_ id: UUID, accountID: UUID? = nil, now: Date = .now) {
        update { book in
            guard let index = book.goals.firstIndex(where: { $0.id == id }) else { return }
            let before = book.goals[index].saved
            book.goals[index].saved = 0
            book.goals[index].recordDeposit()
            book.goals[index].state = .reached
            book.recordGoalMoney(-before, goal: book.goals[index], accountID: accountID, now: now)
        }
    }

    /// Starts a reached goal over: the same target, nothing saved yet.
    func repeatGoal(_ id: UUID, now: Date = .now) {
        update { book in
            guard let index = book.goals.firstIndex(where: { $0.id == id }) else { return }
            book.goals[index].saved = 0
            book.goals[index].recordDeposit()
            book.goals[index].state = .active
            if let date = book.goals[index].desiredDate, date < now { book.goals[index].desiredDate = nil }
        }
    }

    func delete(goal id: UUID) {
        update { book in
            book.goals.removeAll { $0.id == id }
            // The money that moved stays as ordinary records.
            for index in book.records.indices where book.records[index].goalID == id { book.records[index].goalID = nil }
        }
    }

    /// Saves a debt and keeps its opening record (the money that left or arrived) in step with it.
    func save(_ debt: Debt) {
        update { book in
            let old = book
            let category = book.debtsCategoryID(debt.direction == .lent ? .expense : .income)
            let opening = Record(type: Book.openingType(debt.direction), amount: debt.amount, accountID: debt.accountID,
                                 categoryID: category, date: debt.date,
                                 note: "\(debt.direction.verb): \(debt.person)", payee: debt.person, debtID: debt.id)
            if let index = book.debts.firstIndex(where: { $0.id == debt.id }) {
                let oldType = Book.openingType(book.debts[index].direction)
                book.debts[index] = debt
                if let recordIndex = book.records.firstIndex(where: { $0.debtID == debt.id && $0.type == oldType }) {
                    var record = book.records[recordIndex]
                    record.type = opening.type
                    record.amount = debt.amount
                    record.accountID = debt.accountID
                    record.date = debt.date
                    record.payee = debt.person
                    record.categoryID = record.categoryID ?? category
                    book.records[recordIndex] = record
                } else {
                    book.records.append(opening)
                }
            } else {
                book.debts.append(debt)
                book.records.append(opening)
            }
            book.settle(changesFrom: old)
        }
    }

    /// A payment back on the debt. Closes it when nothing is left.
    func addRepayment(to debtID: UUID, amount: Minor, accountID: UUID, date: Date) {
        update { book in
            guard let index = book.debts.firstIndex(where: { $0.id == debtID }), amount > 0 else { return }
            let debt = book.debts[index]
            let category = book.debtsCategoryID(debt.direction == .lent ? .income : .expense)
            book.records.append(Record(type: Book.repaymentType(debt.direction), amount: amount, accountID: accountID,
                                       categoryID: category, date: date,
                                       note: tr("Возврат долга: \(debt.person)"), payee: debt.person, debtID: debtID))
            if book.remaining(debt) == 0 { book.debts[index].setState(.closed, at: date) }
        }
    }

    func setState(_ state: DebtState, debt id: UUID) {
        update { book in
            if let index = book.debts.firstIndex(where: { $0.id == id }) { book.debts[index].setState(state) }
        }
    }

    /// Removes the debt. Its records stay as ordinary records, because the money really moved.
    func delete(debt id: UUID) {
        update { book in
            book.debts.removeAll { $0.id == id }
            for index in book.records.indices where book.records[index].debtID == id { book.records[index].debtID = nil }
        }
    }

    // MARK: Loans

    /// Saves a loan. A new one can also credit its amount to the account as income.
    func save(_ loan: Loan, creditToAccount: Bool = false) {
        update { book in
            var loan = loan
            loan.setHandled(loan.handled)
            var all = book.loans ?? []
            if let index = all.firstIndex(where: { $0.id == loan.id }) {
                all[index] = loan
            } else {
                all.append(loan)
                if creditToAccount {
                    let category = book.debtsCategoryID(.income)
                    book.records.append(Record(type: .income, amount: loan.principal, accountID: loan.accountID, categoryID: category,
                                               date: loan.start, note: tr("Кредит: \(loan.name)"), payee: loan.lender, loanID: loan.id))
                }
            }
            book.loans = all
            book.runLoanAutoPay()
        }
    }

    /// Removes a loan; its records stay as ordinary records.
    func delete(loan id: UUID) {
        update { book in
            book.loans?.removeAll { $0.id == id }
            if book.loans?.isEmpty == true { book.loans = nil }
            for index in book.records.indices where book.records[index].loanID == id { book.records[index].loanID = nil }
        }
    }

    /// Records the next payment of a loan and moves the schedule on.
    func payNextInstallment(of loanID: UUID) {
        defer { NoticeInbox.shared.dismiss(target: .loan(loanID)) }
        update { book in
            guard var loans = book.loans, let index = loans.firstIndex(where: { $0.id == loanID }),
                  let next = book.summary(of: loans[index]).nextInstallment else { return }
            book.records.append(book.paymentRecord(for: loans[index], installment: next))
            loans[index].handled += 1
            book.loans = loans
        }
    }

    /// Money paid ahead of the schedule: leaves the account now, and the later payments get smaller.
    func addExtraPayment(to loanID: UUID, amount: Minor, date: Date) {
        update { book in
            guard amount > 0, var loans = book.loans, let index = loans.firstIndex(where: { $0.id == loanID }) else { return }
            loans[index].extras.append(LoanExtraPayment(date: date, amount: amount, afterPayments: loans[index].handled))
            let category = book.debtsCategoryID(.expense)
            book.records.append(Record(type: .expense, amount: amount, accountID: loans[index].accountID, categoryID: category, date: date,
                                       note: "\(Book.extraPaymentNote): \(loans[index].name)", payee: loans[index].lender, loanID: loanID))
            book.loans = loans
        }
    }

    func setRate(_ code: String, rate: Decimal) {
        update { book in
            guard code != book.baseCurrency, rate > 0 else { return }
            if let index = book.currencies.firstIndex(where: { $0.code == code }) {
                book.currencies[index].rate = rate
            } else {
                book.currencies.append(Currency(code: code, rate: rate))
            }
        }
    }

    func changeBaseCurrency(to code: String) {
        update { $0.changeBaseCurrency(to: code) }
    }

    /// A currency can go only when no account uses it.
    func delete(currency code: String) {
        update { book in
            guard code != book.baseCurrency, !book.accounts.contains(where: { $0.currency == code }) else { return }
            book.currencies.removeAll { $0.code == code }
        }
    }

    func setWidgets(_ widgets: [DashboardWidget]) {
        AppSettings.shared.frequentPlace = widgets.firstIndex(of: .frequent) ?? -1
        update { $0.widgets = widgets.filter { $0 != .frequent } }
    }
}
