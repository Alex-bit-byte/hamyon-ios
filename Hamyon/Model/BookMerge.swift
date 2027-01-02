import Foundation

// Puts together two books that were changed apart. The third one, `base`, is the last book both of them had:
// against it every field shows which device changed it, so edits of different things are all kept.
// Without a base (the first exchange) the later change of an object wins and its lists are united.

extension Book {
    /// `remote` is what the cloud holds now, `base` what it held when this device last exchanged with it.
    static func merged(base: Book?, local: Book, remote: Book, now: Date = .now) -> Book {
        // A book that is empty without a wipe was lost or never started: there is nothing to say against the cloud.
        if !local.isSetUp, !local.wasErased { return remote }
        if local == remote { return remote }
        if let base {
            if local == base { return remote }
            if remote == base { return local }
        } else if remote.isSetUp, local.isUntouched {
            return remote
        }
        var merge = BookMerge(base: base, local: local, remote: remote, now: now)
        return merge.run()
    }

    /// «Стереть всё» left its mark and nothing was started since.
    var wasErased: Bool { !isSetUp && deleted?.contains { $0.kind == Tombstone.everythingKind } == true }

    /// Set up and not used yet: the starting categories and the empty cash account.
    var isUntouched: Bool {
        guard isSetUp, records.isEmpty, planned.isEmpty, goals.isEmpty, debts.isEmpty, allLoans.isEmpty,
              (shopping ?? []).isEmpty, budgets.isEmpty, templates.isEmpty, labels.isEmpty,
              accounts.count == 1, accounts.allSatisfy(\.isStarting) else { return false }
        let starting = StartingCategories()
        return categories.count == starting.count && categories.allSatisfy(starting.has)
    }
}

extension Account {
    /// The cash account every new book starts with, as it was made.
    var isStarting: Bool {
        var made = DefaultData.cashAccount(currency)
        made.id = id
        // The other device may speak another language.
        if spellings("Наличные").contains(name) { made.name = name }
        return unstamped == made
    }
}

/// The categories every new book starts with, whatever language they were made in.
private struct StartingCategories {
    private let made = Dictionary(DefaultData.categories().map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    private let names = DefaultData.nameKeys.mapValues(spellings)

    var count: Int { made.count }

    /// Nobody has touched the category since.
    func has(_ category: Category) -> Bool {
        guard var same = made[category.id] else { return false }
        if names[category.id]?.contains(category.name) == true { same.name = category.name }
        return category.unstamped == same
    }
}

extension Tracked {
    /// Without the change time: what the user sees of it.
    var unstamped: Self { var copy = self; copy.modified = nil; return copy }
    fileprivate var changedAt: Date { modified ?? .distantPast }
}

struct BookMerge {
    private var base: Book?
    private var local: Book
    private var remote: Book
    private let now: Date
    private let localStones: Stones
    private let remoteStones: Stones

    init(base: Book?, local: Book, remote: Book, now: Date) {
        self.base = base
        self.local = local
        self.remote = remote
        self.now = now
        // A wipe counts only between books that already belong together, and only until it was exchanged:
        // an old one must not erase what a device brings to its first exchange.
        let known = Set((base?.deleted ?? []).filter { $0.kind == Tombstone.everythingKind })
        localStones = Stones(local.deleted, wipes: base != nil, known: known)
        remoteStones = Stones(remote.deleted, wipes: base != nil, known: known)
    }

    mutating func run() -> Book {
        alignCurrencies()
        if base == nil { ageStartingCategories() }

        var book = remote
        book.version = max(local.version, remote.version)
        book.widgets = choose(base?.widgets, local.widgets, remote.widgets)
        book.currencies = list(base?.currencies, local.currencies, remote.currencies)
        book.accounts = list(base?.accounts, local.accounts, remote.accounts, Rules(groups: [["currency", "initialBalance"]]))
        book.categories = list(base?.categories, local.categories, remote.categories)
        book.records = list(base?.records, local.records, remote.records, Rules(groups: [
            ["type", "amount", "accountID", "toAccountID", "toAmount", "originalAmount", "originalCurrency", "rate"],
        ])) { _, mine, theirs, record in
            // The category belongs to the type it was chosen for.
            if record.type == .transfer {
                record.categoryID = nil
            } else if mine.type != theirs.type {
                record.categoryID = (record.type == mine.type ? mine : theirs).categoryID
            }
            record.labelIDs = Array(record.labelIDs.prefix(Record.maxLabels))
        }
        book.labels = list(base?.labels, local.labels, remote.labels)
        book.templates = list(base?.templates, local.templates, remote.templates,
                              Rules(groups: [["type", "amount", "accountID", "toAccountID", "categoryID"]]))
        // An empty list of a budget means "everything", so lists are never cut down to nothing.
        book.budgets = list(base?.budgets, local.budgets, remote.budgets, Rules(groups: [["period", "start", "end"]], keepsSets: true))
        book.planned = list(base?.planned, local.planned, remote.planned, Rules(groups: [
            ["type", "amount", "accountID", "toAccountID", "categoryID"], ["startDate", "repeatUnit", "repeatEvery"],
        ]), fix: { Self.joinSchedules($0, $1, $2, &$3) })
        book.goals = list(base?.goals, local.goals, remote.goals) { _, _, _, goal in goal.recount() }
        book.debts = list(base?.debts, local.debts, remote.debts, Rules(groups: [["direction", "accountID", "amount"], ["state", "settledAt"]]))
        let loans = list(base?.loans, local.allLoans, remote.allLoans, Rules(groups: [
            ["principal", "annualRate", "termMonths", "scheme", "start", "firstPayment", "accountID", "customPayment"],
        ])) { earlier, mine, theirs, loan in
            loan.setHandled(min(loan.termMonths, Self.count(earlier?.handled, mine.handled, theirs.handled)))
        }
        book.loans = loans.isEmpty ? nil : loans
        let shopping = list(base?.shopping, local.shopping ?? [], remote.shopping ?? [], fix: { Self.joinShopping($0, $1, $2, &$3) })
        book.shopping = shopping.isEmpty ? nil : shopping

        dropSpareCash(&book)
        repair(&book)
        settleDebts(&book)
        book.deleted = trace(of: book)
        book.isSetUp = !book.accounts.isEmpty
        return book
    }

    // MARK: Before the merge

    /// Budgets, goals and rates are kept in the base currency, so all three books are first brought to the same one.
    private mutating func alignCurrencies() {
        // A wiped book has no currency of its own.
        if local.wasErased { local.baseCurrency = remote.baseCurrency; local.currencies = [] }
        if remote.wasErased { remote.baseCurrency = local.baseCurrency; remote.currencies = [] }
        guard local.baseCurrency != remote.baseCurrency else {
            // Both devices went over to the same one.
            base?.adoptBase(of: remote, rateFrom: nil)
            return
        }
        if let known = base, known.baseCurrency == remote.baseCurrency {
            // Only this device changed it.
            base?.adoptBase(of: local, rateFrom: known)
            remote.adoptBase(of: local, rateFrom: known)
        } else {
            let known = base
            base?.adoptBase(of: remote, rateFrom: known)
            local.adoptBase(of: remote, rateFrom: known?.baseCurrency == local.baseCurrency ? known : nil)
        }
    }

    /// At the first exchange a starting category nobody touched must not beat the one renamed on the other device.
    private mutating func ageStartingCategories() {
        let starting = StartingCategories()
        func age(_ book: inout Book) {
            for index in book.categories.indices where starting.has(book.categories[index]) {
                book.categories[index].modified = nil
            }
        }
        age(&local)
        age(&remote)
    }

    // MARK: Lists of objects

    private struct Rules {
        /// Fields that only make sense together: they come from one device.
        var groups: [[String]] = []
        /// Lists of identifiers in which "empty" has a meaning of its own.
        var keepsSets = false
    }

    /// What was deleted on one side: by identifier, or by a wipe.
    private struct Stones {
        private var dates: [String: Date] = [:]
        private var wiped: Date?

        init(_ stones: [Tombstone]?, wipes: Bool, known: Set<Tombstone>) {
            for stone in stones ?? [] {
                if stone.kind == Tombstone.everythingKind {
                    if wipes, !known.contains(stone) { wiped = max(wiped ?? .distantPast, stone.date) }
                } else {
                    dates[stone.key] = max(dates[stone.key] ?? .distantPast, stone.date)
                }
            }
        }

        func date(_ key: String) -> Date? { [dates[key], wiped].compactMap { $0 }.max() }
    }

    /// Changes that follow from something else (an account moved in the list, an automatic payment, a removed label)
    /// and do not bring back what the other device deleted.
    private static let quietFields: Set<String> = ["modified", "order", "labelIDs", "categoryID", "rate", "handled", "autoPay",
                                                   "plannedPaymentID", "debtID", "loanID", "goalID"]

    private func list<T: Tracked & Codable>(_ base: [T]?, _ local: [T], _ remote: [T], _ rules: Rules = Rules(),
                                            fix: ((T?, T, T, inout T) -> Void)? = nil) -> [T] {
        func table(_ items: [T]) -> [String: T] { Dictionary(items.map { ($0.trackID, $0) }, uniquingKeysWith: { first, _ in first }) }
        let before = table(base ?? []), mine = table(local), theirs = table(remote)
        var result: [T] = []
        result.reserveCapacity(max(local.count, remote.count))
        for item in remote {
            let key = item.trackID, earlier = before[key]
            if let own = mine[key] {
                result.append(join(earlier, own, item, rules, fix))
            } else if survives(item, earlier, deletedAt: localStones.date(T.kind + ":" + key), certain: false) {
                result.append(item)
            }
        }
        for item in local where theirs[item.trackID] == nil {
            let key = item.trackID
            if survives(item, before[key], deletedAt: remoteStones.date(T.kind + ":" + key), certain: true) { result.append(item) }
        }
        return result
    }

    /// Whether an object only one side has stays. `certain`: its absence on the other side is a deletion even without a mark;
    /// the local file may also have lost it, so there only a mark counts.
    private func survives<T: Tracked & Codable>(_ item: T, _ earlier: T?, deletedAt: Date?, certain: Bool) -> Bool {
        guard let earlier else { return deletedAt.map { item.changedAt >= $0 } ?? true }
        guard deletedAt != nil || certain else { return true }
        if item.unstamped == earlier.unstamped { return false }
        if let new = JSONTree.of(item)?.fields, let old = JSONTree.of(earlier)?.fields,
           Set(new.keys).union(old.keys).allSatisfy({ new[$0] == old[$0] || Self.quietFields.contains($0) }) { return false }
        return deletedAt.map { item.changedAt >= $0 } ?? true
    }

    private func join<T: Tracked & Codable>(_ earlier: T?, _ mine: T, _ theirs: T, _ rules: Rules, _ fix: ((T?, T, T, inout T) -> Void)?) -> T {
        let own = mine.unstamped, other = theirs.unstamped
        if own == other { return mine.changedAt > theirs.changedAt ? mine : theirs }
        if let old = earlier?.unstamped {
            if own == old { return theirs }
            if other == old { return mine }
        }
        let localWins = mine.changedAt > theirs.changedAt
        var result = localWins ? mine : theirs
        if let ours = JSONTree.of(own), let foreign = JSONTree.of(other),
           let tree = JSONTree.join(earlier.flatMap { JSONTree.of($0.unstamped) }, ours, foreign, known: earlier != nil,
                                    localWins: localWins, groups: rules.groups, keepsSets: rules.keepsSets),
           let joined: T = tree.value() {
            result = joined
        }
        fix?(earlier, mine, theirs, &result)
        result.modified = max(mine.changedAt, theirs.changedAt)
        return result
    }

    private func choose<T: Equatable>(_ earlier: T?, _ mine: T, _ theirs: T) -> T { theirs == earlier ? mine : theirs }

    // MARK: Particular objects

    /// Payments recorded on both devices are the same payments, so they are not added up.
    private static func count(_ earlier: Int?, _ mine: Int, _ theirs: Int) -> Int {
        guard let earlier else { return max(mine, theirs) }
        if mine == earlier { return theirs }
        if theirs == earlier { return mine }
        return mine < earlier && theirs < earlier ? min(mine, theirs) : max(mine, theirs)
    }

    private static func joinSchedules(_ earlier: PlannedPayment?, _ mine: PlannedPayment, _ theirs: PlannedPayment, _ payment: inout PlannedPayment) {
        func same(_ a: PlannedPayment, _ b: PlannedPayment) -> Bool {
            a.startDate == b.startDate && a.repeatUnit == b.repeatUnit && a.repeatEvery == b.repeatEvery
        }
        guard !same(mine, theirs) else {
            payment.handled = count(earlier?.handled, mine.handled, theirs.handled)
            return
        }
        // The count belongs to the dates it was counted on. What the other device recorded on the old dates stays dealt with.
        let (kept, other) = same(payment, mine) ? (mine, theirs) : (theirs, mine)
        payment.handled = kept.handled
        let calendar = Book()
        if other.handled > (earlier?.handled ?? 0), let next = calendar.nextDate(of: other) {
            payment.handled = max(kept.handled, calendar.occurrencesHandled(of: payment, before: next))
        }
    }

    private static func joinShopping(_ earlier: ShoppingList?, _ mine: ShoppingList, _ theirs: ShoppingList, _ list: inout ShoppingList) {
        list.items = withoutTwins(list.items, mine.items, theirs.items)
        list.staples = withoutTwins(list.staples, mine.staples, theirs.staples)
        list.trimHistory()
    }

    /// The same thing written on both devices is one line, unless the quantities differ.
    private static func withoutTwins(_ items: [ShoppingItem], _ mine: [ShoppingItem], _ theirs: [ShoppingItem]) -> [ShoppingItem] {
        let own = Set(mine.map(\.id)), foreign = Set(theirs.map(\.id))
        var result: [ShoppingItem] = []
        for item in items {
            if own.contains(item.id), !foreign.contains(item.id),
               let twin = result.firstIndex(where: { !own.contains($0.id) && $0.isSameThing(as: item) }) {
                if result[twin].quantity.isEmpty { result[twin].quantity = item.quantity }
                result[twin].price = result[twin].price ?? item.price
                result[twin].done = result[twin].done && item.done
            } else {
                result.append(item)
            }
        }
        return result
    }

    // MARK: After the merge

    /// A second device set up on its own brings one more empty «Наличные»: it is dropped while nothing uses it.
    private func dropSpareCash(_ book: inout Book) {
        let known = Set((base?.accounts ?? []).map(\.id))
        for (own, others) in [(local, remote), (remote, local)] {
            let foreign = Set(others.accounts.map(\.id))
            for account in own.accounts where account.isStarting && !known.contains(account.id) && !foreign.contains(account.id) {
                guard book.accounts.count > 1, book.accounts.contains(where: { foreign.contains($0.id) }), !book.uses(account: account.id) else { continue }
                book.accounts.removeAll { $0.id == account.id }
            }
        }
    }

    /// Nothing may point at what is gone. An account comes back when the other device still wrote to it: money is not lost.
    private func repair(_ book: inout Book) {
        let sources = [local, remote] + [base].compactMap { $0 }
        var accounts = Set(book.accounts.map(\.id))
        var needed = book.debts.map(\.accountID) + book.allLoans.map(\.accountID)
        needed += book.records.map(\.accountID) + book.records.compactMap(\.toAccountID)
        needed += book.planned.map(\.accountID) + book.planned.compactMap(\.toAccountID)
        for id in needed where !accounts.contains(id) {
            guard let account = sources.lazy.compactMap({ $0.account(id) }).first else { continue }
            book.accounts.append(account)
            accounts.insert(id)
        }

        for index in book.categories.indices {
            guard let parentID = book.categories[index].parentID else { continue }
            // Only two levels: a parent that is gone, or has become a child itself, leaves the category on top.
            if let parent = book.category(parentID), parent.parentID == nil, parent.id != book.categories[index].id {
                book.categories[index].kind = parent.kind
            } else {
                book.categories[index].parentID = nil
            }
        }
        let categories = Set(book.categories.map(\.id))
        var replaced: [UUID: UUID?] = [:]
        func category(_ id: UUID?) -> UUID? {
            guard let id, !categories.contains(id) else { return id }
            if let found = replaced[id] { return found }
            // As when a category is deleted by hand: its records move to the parent.
            let parent = sources.lazy.compactMap { $0.category(id) }.first?.parentID
            let new = parent.flatMap { categories.contains($0) ? $0 : nil }
            replaced[id] = .some(new)
            return new
        }
        let labels = Set(book.labels.map(\.id)), planned = Set(book.planned.map(\.id)), debts = Set(book.debts.map(\.id))
        let loans = Set(book.allLoans.map(\.id)), goals = Set(book.goals.map(\.id))
        for index in book.records.indices {
            var record = book.records[index]
            record.categoryID = category(record.categoryID)
            if !record.labelIDs.allSatisfy(labels.contains) { record.labelIDs.removeAll { !labels.contains($0) } }
            if let id = record.plannedPaymentID, !planned.contains(id) { record.plannedPaymentID = nil }
            if let id = record.debtID, !debts.contains(id) { record.debtID = nil }
            if let id = record.loanID, !loans.contains(id) { record.loanID = nil }
            if let id = record.goalID, !goals.contains(id) { record.goalID = nil }
            book.records[index] = record
        }
        for index in book.planned.indices {
            book.planned[index].categoryID = category(book.planned[index].categoryID)
            book.planned[index].labelIDs.removeAll { !labels.contains($0) }
        }
        for index in book.templates.indices {
            book.templates[index].categoryID = category(book.templates[index].categoryID)
            book.templates[index].labelIDs.removeAll { !labels.contains($0) }
            if let id = book.templates[index].accountID, !accounts.contains(id) { book.templates[index].accountID = nil }
            if let id = book.templates[index].toAccountID, !accounts.contains(id) { book.templates[index].toAccountID = nil }
        }
        let counted = Set(book.budgets.flatMap { $0.categoryIDs + $0.accountIDs + $0.labelIDs })
        book.removeFromBudgets(counted.subtracting(accounts).subtracting(categories).subtracting(labels))

        // Every account needs its currency, and the base one always costs one.
        for code in [book.baseCurrency] + book.accounts.map(\.currency) where !book.currencies.contains(where: { $0.code == code }) {
            book.currencies.append(sources.lazy.compactMap { $0.currencies.first { $0.code == code } }.first ?? Currency(code: code, rate: 1))
        }
        if let index = book.currencies.firstIndex(where: { $0.code == book.baseCurrency }) { book.currencies[index].rate = 1 }
        if book.accounts.isEmpty { book.currencies = book.currencies.filter { $0.code == book.baseCurrency } }
    }

    /// Repayments made apart may close a debt together, and a repayment deleted elsewhere may open it again.
    private func settleDebts(_ book: inout Book) {
        guard !book.debts.isEmpty else { return }
        func light(_ book: Book) -> Book { var copy = book; copy.records = book.records.filter { $0.debtID != nil }; return copy }
        let merged = light(book), sides = [light(local), light(remote)]
        for index in book.debts.indices {
            let debt = book.debts[index]
            let own = sides.compactMap { side in side.debts.first { $0.id == debt.id }.map { (debt: $0, repaid: side.repaid($0), left: side.remaining($0)) } }
            let repaid = merged.repaid(debt), left = merged.remaining(debt)
            if debt.state == .active, left == 0, !own.isEmpty, own.allSatisfy({ $0.left > 0 }) {
                // The same date on every device.
                book.debts[index].setState(.closed, at: merged.repayments(of: debt).first?.date ?? debt.date)
            } else if debt.state == .closed, left > 0 {
                let closed = own.filter { $0.debt.state == .closed }
                if !closed.isEmpty, closed.allSatisfy({ repaid < $0.repaid || debt.amount > $0.debt.amount }) { book.debts[index].setState(.active) }
            }
        }
    }

    /// The marks of both books, without what is alive again and without the expired ones.
    private func trace(of book: Book) -> [Tombstone]? {
        var alive = Set<String>()
        func add<T: Tracked>(_ items: [T]) { for item in items { alive.insert(T.kind + ":" + item.trackID) } }
        add(book.currencies); add(book.accounts); add(book.categories); add(book.records); add(book.labels); add(book.templates)
        add(book.budgets); add(book.planned); add(book.goals); add(book.debts); add(book.allLoans); add(book.shopping ?? [])
        let own = (local.deleted ?? []).filter { base != nil || $0.kind != Tombstone.everythingKind }
        var latest: [String: Tombstone] = [:]
        var order: [String] = []
        for stone in (remote.deleted ?? []) + own where !alive.contains(stone.key) && now.timeIntervalSince(stone.date) < Book.tombstoneLife {
            if let known = latest[stone.key] {
                if stone.date > known.date { latest[stone.key] = stone }
            } else {
                latest[stone.key] = stone
                order.append(stone.key)
            }
        }
        return order.isEmpty ? nil : order.compactMap { latest[$0] }
    }
}

// MARK: - Helpers of the merge

private extension Tombstone {
    var key: String { kind + ":" + id }
}

extension Tombstone {
    nonisolated static let everythingKind = "everything"
}

private extension Goal {
    /// The deposits are the truth, `saved` is their sum. The same money taken out on both devices would leave less
    /// than nothing: a correction evens it out, the same one on every device.
    mutating func recount() {
        let list = deposits ?? []
        let sum = list.reduce(Minor(0)) { $0 + $1.amount }
        if sum < 0 {
            let tag = list.map(\.id.uuidString).sorted().joined()
            deposits = list + [GoalEntry(id: UUID.derived(id, "goal.even." + tag), date: list.map(\.date).max() ?? .now, amount: -sum)]
        }
        saved = max(0, sum)
        if state == .reached, saved > 0 { state = .active }
    }
}

private extension Book {
    func uses(account id: UUID) -> Bool {
        records.contains { $0.accountID == id || $0.toAccountID == id } || planned.contains { $0.accountID == id || $0.toAccountID == id }
            || debts.contains { $0.accountID == id } || allLoans.contains { $0.accountID == id }
            || templates.contains { $0.accountID == id || $0.toAccountID == id } || budgets.contains { $0.accountIDs.contains(id) }
    }

    /// Takes over the base currency of another book. The rate comes from `known` (the book both started from),
    /// so what neither device touched is restated to the same numbers on both.
    mutating func adoptBase(of other: Book, rateFrom known: Book?) {
        let code = other.baseCurrency
        guard code != baseCurrency else { return }
        func listed(_ book: Book?) -> Decimal? {
            guard let book, book.baseCurrency == baseCurrency else { return nil }
            return book.currencies.first { $0.code == code && $0.rate > 0 }?.rate
        }
        let back = other.currencies.first { $0.code == baseCurrency && $0.rate > 0 }.map { 1 / $0.rate }
        restate(in: code, at: listed(known) ?? listed(self) ?? back ?? 1)
    }
}

/// Any value of the data file, taken apart into its fields. Numbers stay exact.
nonisolated indirect enum JSONTree: Codable, Equatable {
    case null, bool(Bool), number(Decimal), text(String), list([JSONTree]), object([String: JSONTree])

    init(from decoder: Decoder) throws {
        let box = try decoder.singleValueContainer()
        if box.decodeNil() { self = .null }
        else if let value = try? box.decode(Bool.self) { self = .bool(value) }
        else if let value = try? box.decode(Decimal.self) { self = .number(value) }
        else if let value = try? box.decode(String.self) { self = .text(value) }
        else if let value = try? box.decode([JSONTree].self) { self = .list(value) }
        else { self = .object(try box.decode([String: JSONTree].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var box = encoder.singleValueContainer()
        switch self {
        case .null: try box.encodeNil()
        case .bool(let value): try box.encode(value)
        case .number(let value): try box.encode(value)
        case .text(let value): try box.encode(value)
        case .list(let value): try box.encode(value)
        case .object(let value): try box.encode(value)
        }
    }

    static func of<T: Encodable>(_ value: T) -> JSONTree? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return (try? encoder.encode(value)).flatMap { try? JSONDecoder().decode(JSONTree.self, from: $0) }
    }

    func value<T: Decodable>() -> T? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? JSONEncoder().encode(self)).flatMap { try? decoder.decode(T.self, from: $0) }
    }

    var fields: [String: JSONTree]? { if case .object(let value) = self { value } else { nil } }
    private var elements: [JSONTree]? { if case .list(let value) = self { value } else { nil } }
    private var id: String? { if case .text(let value)? = fields?["id"] { value } else { nil } }
    private var amount: Decimal? { if case .number(let value) = self { value } else { nil } }

    /// Joins two versions of one value. `known`: there is an earlier version to compare with, and `base` is it (nil: it had none).
    static func join(_ base: JSONTree?, _ mine: JSONTree?, _ theirs: JSONTree?, known: Bool, localWins: Bool,
                     groups: [[String]] = [], keepsSets: Bool = false, name: String = "") -> JSONTree? {
        if mine == theirs { return mine }
        if known {
            if mine == base { return theirs }
            if theirs == base { return mine }
        }
        let winner = localWins ? mine : theirs
        // How many times a thing was bought: both devices' purchases count.
        if name == "bought." {
            let a = mine?.amount ?? 0, b = theirs?.amount ?? 0, start = base?.amount ?? 0
            return .number(known ? max(0, a + b - start) : max(a, b))
        }
        if let a = mine?.fields, let b = theirs?.fields {
            let old = base?.fields ?? [:]
            var result: [String: JSONTree] = [:]
            var done = Set<String>()
            for group in groups {
                func part(_ all: [String: JSONTree]) -> [JSONTree?] { group.map { all[$0] } }
                let own = part(a), foreign = part(b), earlier = part(old)
                let fromLocal = own == foreign ? localWins : known && own == earlier ? false : known && foreign == earlier ? true : localWins
                for key in group { result[key] = fromLocal ? a[key] : b[key] }
                done.formUnion(group)
            }
            for key in Set(a.keys).union(b.keys).union(old.keys) where !done.contains(key) {
                result[key] = join(old[key], a[key], b[key], known: known, localWins: localWins, keepsSets: keepsSets,
                                   name: name == "bought" ? "bought." : key)
            }
            return .object(result)
        }
        if let a = mine?.elements, let b = theirs?.elements {
            if (a + b).allSatisfy({ $0.id != nil }) {
                return .list(joinItems(base?.elements ?? [], a, b, known: known, localWins: localWins))
            }
            guard ["labelIDs", "categoryIDs", "accountIDs", "photos", "history"].contains(name) else { return winner }
            return joinSet(base?.elements ?? [], a, b, known: known, name: name, keepsSets: keepsSets) ?? winner
        }
        return winner
    }

    /// Lists of things with identifiers: deposits, extra payments, what to buy.
    private static func joinItems(_ base: [JSONTree], _ mine: [JSONTree], _ theirs: [JSONTree], known: Bool, localWins: Bool) -> [JSONTree] {
        func table(_ items: [JSONTree]) -> [String: JSONTree] { Dictionary(items.map { ($0.id ?? "", $0) }, uniquingKeysWith: { first, _ in first }) }
        let before = table(base), own = table(mine), foreign = table(theirs)
        // Gone on the other device: it stays only when it was changed here since. A tick in the basket is not such a change.
        func stays(_ item: JSONTree) -> Bool {
            guard known, let old = before[item.id ?? ""] else { return true }
            var new = item.fields ?? [:], earlier = old.fields ?? [:]
            new["done"] = nil
            earlier["done"] = nil
            return new != earlier
        }
        var result: [JSONTree] = []
        for item in theirs {
            let id = item.id ?? ""
            if let here = own[id] {
                if let joined = join(before[id], here, item, known: known && before[id] != nil, localWins: localWins) { result.append(joined) }
            } else if stays(item) {
                result.append(item)
            }
        }
        return result + mine.filter { foreign[$0.id ?? ""] == nil && stays($0) }
    }

    /// Lists without order: what each device added is added, what each took out is out. Nil when that cannot be told.
    private static func joinSet(_ base: [JSONTree], _ mine: [JSONTree], _ theirs: [JSONTree], known: Bool, name: String, keepsSets: Bool) -> JSONTree? {
        guard known || name == "photos" || name == "history" else { return nil }
        if keepsSets, base.isEmpty || mine.isEmpty || theirs.isEmpty { return nil }
        var result: [JSONTree] = []
        for item in theirs + mine where !result.contains(item) {
            if known, base.contains(item), !mine.contains(item) || !theirs.contains(item) { continue }
            result.append(item)
        }
        return keepsSets && result.isEmpty ? nil : .list(result)
    }
}
