import CryptoKit
import Foundation

// Everything here prepares the book for syncing between devices: stable identifiers,
// a "last changed" time on every object, and a trace of what was deleted.

extension UUID {
    /// The same identifier on every device for the same parent and tag (SHA-256 of both, shaped as a UUID).
    static func derived(_ parent: UUID, _ tag: String) -> UUID {
        derived(parent.uuidString + "/" + tag)
    }

    static func derived(_ text: String) -> UUID {
        var bytes = Array(SHA256.hash(data: Data(("hamyon:" + text).utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}

/// Something that was deleted: which kind of thing, its identifier and when.
nonisolated struct Tombstone: Codable, Hashable {
    var kind: String
    var id: String
    var date: Date

    /// Everything that existed before `date` was wiped ("Стереть всё").
    static func everything(_ date: Date) -> Tombstone { Tombstone(kind: everythingKind, id: "", date: date) }
}

/// An object whose changes and deletion are tracked.
protocol Tracked: Equatable {
    var modified: Date? { get set }
    var trackID: String { get }
    static var kind: String { get }
}

extension Tracked where Self: Identifiable, ID == UUID {
    var trackID: String { id.uuidString }
}

extension Currency: Tracked { var trackID: String { code }; static let kind = "currency" }
extension Account: Tracked { static let kind = "account" }
extension Category: Tracked { static let kind = "category" }
extension Record: Tracked { static let kind = "record" }
extension RecordLabel: Tracked { static let kind = "label" }
extension RecordTemplate: Tracked { static let kind = "template" }
extension Budget: Tracked { static let kind = "budget" }
extension PlannedPayment: Tracked { static let kind = "planned" }
extension Goal: Tracked { static let kind = "goal" }
extension Debt: Tracked { static let kind = "debt" }
extension Loan: Tracked { static let kind = "loan" }
extension ShoppingList: Tracked { static let kind = "shopping" }

extension Book {
    /// Tombstones older than this are dropped.
    static let tombstoneLife: TimeInterval = 365 * 86_400

    /// Called by `Store` after every change, with the book as it was before:
    /// stamps what changed, remembers what disappeared, and gives new records their rate.
    mutating func track(changesFrom old: Book, now: Date = .now) {
        // Whole seconds, so the time survives the file's date format unchanged.
        let stamp = Date(timeIntervalSince1970: now.timeIntervalSince1970.rounded(.down))
        fillRates(changesFrom: old)

        var gone: [Tombstone] = []
        var alive = Set<String>()
        Book.pass(&currencies, old.currencies, stamp, &gone, &alive)
        Book.pass(&accounts, old.accounts, stamp, &gone, &alive)
        Book.pass(&categories, old.categories, stamp, &gone, &alive)
        Book.pass(&records, old.records, stamp, &gone, &alive)
        Book.pass(&labels, old.labels, stamp, &gone, &alive)
        Book.pass(&templates, old.templates, stamp, &gone, &alive)
        Book.pass(&budgets, old.budgets, stamp, &gone, &alive)
        Book.pass(&planned, old.planned, stamp, &gone, &alive)
        Book.pass(&goals, old.goals, stamp, &gone, &alive)
        Book.pass(&debts, old.debts, stamp, &gone, &alive)
        var allLoans = loans ?? []
        Book.pass(&allLoans, old.loans ?? [], stamp, &gone, &alive)
        if loans != nil { loans = allLoans }
        var allShopping = shopping ?? []
        Book.pass(&allShopping, old.shopping ?? [], stamp, &gone, &alive)
        if shopping != nil { shopping = allShopping }

        // The change may have replaced the whole book, so the earlier trace comes from both sides.
        var trace: [Tombstone] = []
        var seen = Set<String>()
        for stone in (old.deleted ?? []) + (deleted ?? []) + gone {
            let key = stone.kind + ":" + stone.id
            guard !alive.contains(key), seen.insert(key).inserted,
                  stamp.timeIntervalSince(stone.date) < Book.tombstoneLife else { continue }
            trace.append(stone)
        }
        deleted = trace.isEmpty ? nil : trace
    }

    private static func pass<T: Tracked>(_ items: inout [T], _ old: [T], _ stamp: Date, _ gone: inout [Tombstone], _ alive: inout Set<String>) {
        let before = Dictionary(old.map { ($0.trackID, $0) }, uniquingKeysWith: { first, _ in first })
        var present = Set<String>()
        for index in items.indices {
            let key = items[index].trackID
            present.insert(key)
            if before[key] != items[index] { items[index].modified = stamp }
            alive.insert(T.kind + ":" + key)
        }
        for key in before.keys where !present.contains(key) {
            gone.append(Tombstone(kind: T.kind, id: key, date: stamp))
        }
    }

    /// A new record (or one moved to an account in another currency) remembers today's rate,
    /// so later rate changes do not rewrite the statistics of the past.
    private mutating func fillRates(changesFrom old: Book) {
        let before = Dictionary(old.records.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let currencies = Dictionary(accounts.map { ($0.id, $0.currency) }, uniquingKeysWith: { first, _ in first })
        for index in records.indices {
            let record = records[index]
            let currency = currencies[record.accountID] ?? baseCurrency
            if let earlier = before[record.id] {
                guard earlier.accountID != record.accountID, old.currency(of: earlier.accountID) != currency else { continue }
                records[index].rate = currency == baseCurrency ? nil : rate(currency)
            } else if record.rate == nil, currency != baseCurrency {
                records[index].rate = rate(currency)
            }
        }
    }

    /// A record's amount in the base currency: at the rate it was made with, or at today's when it has none.
    func inBase(_ record: Record) -> Minor {
        if let rate = record.rate { return Money.minor(Money.decimal(record.amount) * rate) }
        return toBase(record.amount, currency(of: record.accountID))
    }
}

// MARK: - Stable identifiers

extension DefaultData {
    static func categoryID(_ name: String, kind: CategoryKind, parent: String? = nil) -> UUID {
        UUID.derived("category/\(kind.rawValue)/\(parent ?? "")/\(name)")
    }

    static let debtsCategoryName = "Долги и займы"
    static let goalsCategoryName = "Цели и накопления"
    static let otherExpenseName = "Прочее"
    static let otherIncomeName = "Другой доход"
}

extension Book {
    /// The category debts and loans write their records to: the built-in one, or one the user named the same.
    func debtsCategoryID(_ kind: CategoryKind) -> UUID? {
        let stable = DefaultData.categoryID(DefaultData.debtsCategoryName, kind: kind)
        if categories.contains(where: { $0.id == stable }) { return stable }
        return categories.first { spellings(DefaultData.debtsCategoryName).contains($0.name) && $0.parentID == nil && $0.kind == kind }?.id
    }

    /// The category money moved to or from a goal is written to; made on first use and the same on every device.
    mutating func goalsCategoryID(_ kind: CategoryKind) -> UUID {
        let stable = DefaultData.categoryID(DefaultData.goalsCategoryName, kind: kind)
        if categories.contains(where: { $0.id == stable }) { return stable }
        if let named = categories.first(where: { spellings(DefaultData.goalsCategoryName).contains($0.name) && $0.parentID == nil && $0.kind == kind }) { return named.id }
        categories.append(Category(id: stable, name: Language.shared.text(DefaultData.goalsCategoryName), kind: kind, icon: "flag.fill", color: 3))
        return stable
    }

    /// The category for money of unknown origin: «Прочее» or «Другой доход», the one the user named the same,
    /// or the starting one made again if it was deleted. The same on every device.
    mutating func otherCategoryID(_ kind: CategoryKind) -> UUID {
        let name = kind == .income ? DefaultData.otherIncomeName : DefaultData.otherExpenseName
        let stable = DefaultData.categoryID(name, kind: kind)
        if categories.contains(where: { $0.id == stable }) { return stable }
        if let named = categories.first(where: { spellings(name).contains($0.name) && $0.parentID == nil && $0.kind == kind }) { return named.id }
        categories.append(Category(id: stable, name: Language.shared.text(name), kind: kind,
                                   icon: kind == .income ? "plus.circle.fill" : "square.grid.2x2.fill", color: kind == .income ? 2 : 6))
        return stable
    }

    /// The record a planned payment makes for the occurrence on `date` gets this identifier on every device.
    func plannedRecordID(_ payment: PlannedPayment, on date: Date) -> UUID {
        UUID.derived(payment.id, "planned.\(Int(date.timeIntervalSince1970))")
    }

    func loanRecordID(_ loan: Loan, installment index: Int) -> UUID {
        UUID.derived(loan.id, "loan.\(index)")
    }
}

// MARK: - Opening older files

extension Book {
    /// Brings a book from an older file up to the current format. Safe to call on a current one.
    mutating func migrate() {
        if version < 2 { adoptStableCategoryIDs() }
        for index in goals.indices where goals[index].deposits == nil && goals[index].saved != 0 {
            goals[index].deposits = [GoalEntry(id: UUID.derived(goals[index].id, "goal.initial"),
                                                 date: Date(timeIntervalSince1970: 0), amount: goals[index].saved)]
        }
        // Older files marked a goal reached as soon as it was full; now that means the money was taken out.
        for index in goals.indices where goals[index].state == .reached && goals[index].saved > 0 {
            goals[index].state = .active
        }
        // An account in a currency the file has no rate for would silently count one to one:
        // list the currency, so it is visible in Валюты and can be given its rate.
        for code in Set(accounts.map(\.currency)).sorted() where code != baseCurrency && !currencies.contains(where: { $0.code == code }) {
            currencies.append(Currency(code: code, rate: 1))
        }
        version = max(version, Book.currentVersion)
    }

    /// The starting categories the user has not renamed take the identifiers every device agrees on,
    /// and everything that points at them follows.
    mutating func adoptStableCategoryIDs() {
        var moved: [UUID: UUID] = [:]
        let taken = Set(categories.map(\.id))
        for seed in DefaultData.stableCategories {
            let stable = DefaultData.categoryID(seed.name, kind: seed.kind, parent: seed.parent)
            guard !taken.contains(stable) else { continue }
            let parentID = seed.parent.map { DefaultData.categoryID($0, kind: seed.kind) }
            guard let match = categories.first(where: {
                $0.name == seed.name && $0.kind == seed.kind && moved[$0.id] == nil
                    && $0.parentID.map({ moved[$0] ?? $0 }) == parentID
            }) else { continue }
            moved[match.id] = stable
        }
        guard !moved.isEmpty else { return }
        func new(_ id: UUID?) -> UUID? { id.map { moved[$0] ?? $0 } }
        for index in categories.indices {
            categories[index].id = moved[categories[index].id] ?? categories[index].id
            categories[index].parentID = new(categories[index].parentID)
        }
        for index in records.indices { records[index].categoryID = new(records[index].categoryID) }
        for index in planned.indices { planned[index].categoryID = new(planned[index].categoryID) }
        for index in templates.indices { templates[index].categoryID = new(templates[index].categoryID) }
        for index in budgets.indices { budgets[index].categoryIDs = budgets[index].categoryIDs.map { moved[$0] ?? $0 } }
    }
}

// MARK: - Goals

extension Goal {
    /// The whole target is put aside and not yet taken out.
    var isFull: Bool { target > 0 && saved >= target }

    /// Keeps the list of deposits in step with `saved` after it was changed: the difference becomes a new deposit.
    mutating func recordDeposit(now: Date = .now) {
        let sum = (deposits ?? []).reduce(Minor(0)) { $0 + $1.amount }
        guard sum != saved else { return }
        deposits = (deposits ?? []) + [GoalEntry(date: now, amount: saved - sum)]
    }
}
