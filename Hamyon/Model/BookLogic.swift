import Foundation

// MARK: - Lookups and currencies

extension Book {
    func account(_ id: UUID?) -> Account? {
        guard let id else { return nil }
        return accounts.first { $0.id == id }
    }

    func category(_ id: UUID?) -> Category? {
        guard let id else { return nil }
        return categories.first { $0.id == id }
    }

    func label(_ id: UUID) -> RecordLabel? { labels.first { $0.id == id } }

    /// Accounts in the user's order; archived ones only when asked.
    func sortedAccounts(includeArchived: Bool = false) -> [Account] {
        accounts.filter { includeArchived || !$0.archived }.sorted { ($0.order, $0.name) < ($1.order, $1.name) }
    }

    func topCategories(_ kind: CategoryKind) -> [Category] {
        categories.filter { $0.parentID == nil && $0.kind == kind }
    }

    func children(of id: UUID) -> [Category] {
        categories.filter { $0.parentID == id }
    }

    /// The top-level category a record counts under in charts.
    func rootCategory(_ id: UUID?) -> Category? {
        guard let category = category(id) else { return nil }
        return category.parentID.flatMap { self.category($0) } ?? category
    }

    /// The category itself and all its subcategories, for filters and budgets.
    func expandCategories(_ ids: [UUID]) -> Set<UUID> {
        var result = Set(ids)
        for id in ids { result.formUnion(children(of: id).map(\.id)) }
        return result
    }

    /// A tap on a category in a multiple choice (budgets). Any number of categories can be ticked. A tap on a
    /// parent ticks only it (the whole category, subcategories included) or clears the whole family; a tap on a
    /// subcategory ticks just that one instead of the whole category. Untick the last one: the whole category again.
    func toggling(_ id: UUID, in selection: [UUID]) -> [UUID] {
        guard let category = category(id) else { return selection }
        var result = selection.filter { self.category($0) != nil }
        if let parentID = category.parentID {
            if result.contains(id) { result.removeAll { $0 == id } } else { result.append(id) }
            let siblings = children(of: parentID).map(\.id)
            result.removeAll { $0 == parentID }
            if !siblings.isEmpty, siblings.allSatisfy(result.contains) {
                result.append(parentID)
            } else if !selection.contains(parentID), selection.contains(id), !siblings.contains(where: result.contains) {
                result.append(parentID)
            }
        } else {
            let family = children(of: id).map(\.id) + [id]
            if family.contains(where: result.contains) { result.removeAll(where: family.contains) } else { result.append(id) }
        }
        return result
    }

    /// The categories a budget is about, for its icons: a subcategory is left out when its parent is ticked too.
    func budgetCategories(_ budget: Budget) -> [Category] {
        let chosen = budget.categoryIDs.compactMap { category($0) }
        let ids = Set(chosen.map(\.id))
        return chosen.filter { $0.parentID.map(ids.contains) != true }
    }

    /// Whether a category itself is ticked.
    func isChosen(_ category: Category, in selection: [UUID]) -> Bool {
        selection.contains(category.id)
    }

    func rate(_ code: String) -> Decimal {
        if code == baseCurrency { return 1 }
        return currencies.first { $0.code == code }?.rate ?? 1
    }

    /// An amount in one currency converted to another through the base currency, rounded to minor units.
    func convert(_ amount: Minor, from: String, to: String) -> Minor {
        guard from != to else { return amount }
        return Money.minor(Money.decimal(amount) * rate(from) / rate(to))
    }

    /// An amount in `code` converted to the base currency, rounded to minor units.
    func toBase(_ amount: Minor, _ code: String) -> Minor {
        code == baseCurrency ? amount : Money.minor(Money.decimal(amount) * rate(code))
    }

    func currency(of accountID: UUID?) -> String {
        account(accountID)?.currency ?? baseCurrency
    }
}

// MARK: - Base currency

extension Book {
    /// Makes another currency the base one. Rates are restated against it, and the amounts kept in the base
    /// currency (budgets, goals, shopping prices) are converted; records and accounts keep their own currencies.
    /// Needs a rate for the new base. Returns false when there is none.
    @discardableResult
    mutating func changeBaseCurrency(to code: String) -> Bool {
        guard code != baseCurrency, let newRate = currencies.first(where: { $0.code == code })?.rate, newRate > 0 else { return false }
        restate(in: code, at: newRate)
        return true
    }

    /// Restates the whole book in `code`, one unit of which costs `newRate` of the present base currency.
    mutating func restate(in code: String, at newRate: Decimal) {
        guard code != baseCurrency, newRate > 0 else { return }
        if !currencies.contains(where: { $0.code == code }) { currencies.append(Currency(code: code, rate: newRate)) }
        func restate(_ amount: Minor) -> Minor { Money.minor(Money.decimal(amount) / newRate) }
        for index in currencies.indices {
            currencies[index].rate = currencies[index].code == code ? 1 : currencies[index].rate / newRate
        }
        for index in budgets.indices { budgets[index].amount = restate(budgets[index].amount) }
        for index in goals.indices {
            goals[index].target = restate(goals[index].target)
            goals[index].saved = restate(goals[index].saved)
            if var deposits = goals[index].deposits {
                for deposit in deposits.indices { deposits[deposit].amount = restate(deposits[deposit].amount) }
                goals[index].deposits = deposits
                // Rounded one by one, the deposits may differ from the total by a diram: the total follows them.
                goals[index].saved = deposits.reduce(Minor(0)) { $0 + $1.amount }
            }
        }
        if var lists = shopping {
            for list in lists.indices {
                for item in lists[list].items.indices { lists[list].items[item].price = lists[list].items[item].price.map(restate) }
                for item in lists[list].staples.indices { lists[list].staples[item].price = lists[list].staples[item].price.map(restate) }
                lists[list].prices = lists[list].prices.mapValues(restate)
            }
            shopping = lists
        }
        // Records keep the worth they had: their rates are restated against the new base.
        let oldBase = baseCurrency
        for index in records.indices {
            let currency = currency(of: records[index].accountID)
            if currency == code {
                records[index].rate = nil
            } else if let rate = records[index].rate {
                records[index].rate = rate / newRate
            } else if currency == oldBase {
                records[index].rate = 1 / newRate
            }
        }
        baseCurrency = code
    }
}

// MARK: - Balances

/// Where the money on a new account comes from.
enum OpeningMoney: Equatable {
    /// It was there before the account got into the book: the starting balance.
    case existing
    /// It came today, as «Другой доход».
    case income
    /// It was moved from another account of the book.
    case transfer(from: UUID)
}

extension Book {
    /// Adds a new account that holds `amount` today. Income and a transfer become records, so the account starts from zero.
    mutating func open(_ account: Account, holding amount: Minor, money: OpeningMoney, now: Date = .now) {
        var new = account
        new.order = (accounts.map(\.order).max() ?? -1) + 1
        new.initialBalance = 0
        accounts.append(new)
        switch money {
        case .income where amount > 0:
            let category = otherCategoryID(.income)
            records.append(Record(type: .income, amount: amount, accountID: new.id, categoryID: category, date: now))
        case .transfer(let from) where amount > 0 && self.account(from) != nil:
            let currency = currency(of: from)
            let taken = convert(amount, from: new.currency, to: currency)
            records.append(Record(type: .transfer, amount: taken, accountID: from, toAccountID: new.id,
                                  toAmount: currency == new.currency ? nil : amount, date: now))
        default:
            accounts[accounts.count - 1].initialBalance = amount
        }
    }

    /// How a record changes one account's balance, in that account's currency.
    func effect(of record: Record, on accountID: UUID) -> Minor {
        switch record.type {
        case .expense: return record.accountID == accountID ? -record.amount : 0
        case .income: return record.accountID == accountID ? record.amount : 0
        case .transfer:
            var change: Minor = 0
            if record.accountID == accountID { change -= record.amount }
            if record.toAccountID == accountID { change += record.toAmount ?? record.amount }
            return change
        }
    }

    /// Initial balance plus every record before `date`. When nil, up to the end of today: a record dated
    /// ahead changes the balance only when its day comes.
    func balance(of accountID: UUID, at date: Date? = nil) -> Minor {
        guard let account = account(accountID) else { return 0 }
        let limit = date ?? Date.now.endOfDay
        return records.reduce(account.initialBalance) { sum, record in
            record.date < limit ? sum + effect(of: record, on: accountID) : sum
        }
    }

    /// Makes the account hold `amount` today. `recorded` writes the difference as income or an expense of today;
    /// otherwise the starting balance moves, and with it the balance of every day before.
    mutating func setBalance(of accountID: UUID, to amount: Minor, recorded: Bool, now: Date = .now) {
        guard let index = accounts.firstIndex(where: { $0.id == accountID }) else { return }
        let difference = amount - balance(of: accountID, at: now.endOfDay)
        guard difference != 0 else { return }
        if recorded {
            let kind: CategoryKind = difference > 0 ? .income : .expense
            records.append(Record(type: difference > 0 ? .income : .expense, amount: abs(difference), accountID: accountID,
                                  categoryID: otherCategoryID(kind), date: now, note: tr("Изменение суммы на счёте")))
        } else {
            accounts[index].initialBalance += difference
        }
    }

    /// What the records dated after today will change on the account; nil when there are none.
    func expected(on accountID: UUID, now: Date = .now) -> Minor? {
        let ahead = records.filter { $0.date >= now.endOfDay && ($0.accountID == accountID || $0.toAccountID == accountID) }
        return ahead.isEmpty ? nil : ahead.reduce(0) { $0 + effect(of: $1, on: accountID) }
    }

    /// The account's balance right after each of its records, oldest first, as on a bank statement.
    func runningBalances(of accountID: UUID) -> [UUID: Minor] {
        guard let account = account(accountID) else { return [:] }
        let ordered = records.enumerated()
            .filter { $0.element.accountID == accountID || $0.element.toAccountID == accountID }
            .sorted { ($0.element.date, $0.offset) < ($1.element.date, $1.offset) }
        var balance = account.initialBalance
        var result: [UUID: Minor] = [:]
        for (_, record) in ordered {
            balance += effect(of: record, on: accountID)
            result[record.id] = balance
        }
        return result
    }

    /// Accounts that count in the totals: not archived, not excluded.
    var statsAccountIDs: Set<UUID> {
        Set(accounts.filter { !$0.archived && !$0.excludedFromStats }.map(\.id))
    }

    /// Sum of the counted accounts in the base currency, before `date` (up to the end of today when nil).
    func totalBalance(at date: Date? = nil, accounts ids: Set<UUID>? = nil) -> Minor {
        let ids = ids ?? statsAccountIDs
        return accounts.filter { ids.contains($0.id) }.reduce(0) { sum, account in
            sum + toBase(balance(of: account.id, at: date), account.currency)
        }
    }

    /// The same money as in `totalBalance`, not converted: a sum for each currency, the main one first,
    /// then the largest. Currencies with nothing in them are left out.
    func balancesByCurrency() -> [(currency: String, amount: Minor)] {
        let ids = statsAccountIDs
        var sums: [String: Minor] = [:]
        for account in accounts where ids.contains(account.id) { sums[account.currency, default: 0] += balance(of: account.id) }
        return sums.filter { $0.value != 0 }
            .sorted { a, b in
                if (a.key == baseCurrency) != (b.key == baseCurrency) { return a.key == baseCurrency }
                let (left, right) = (abs(toBase(a.value, a.key)), abs(toBase(b.value, b.key)))
                return left == right ? a.key < b.key : left > right
            }
            .map { (currency: $0.key, amount: $0.value) }
    }
}

/// What was on the accounts, what the period changed and what is left: `start + income − expense + other = end`.
struct PeriodResult: Equatable {
    let start: Minor
    let income: Minor
    let expense: Minor
    let end: Minor
    /// Some records of the period are dated after today: `end` is still to come.
    let isAhead: Bool

    /// What income and expenses do not explain: records on accounts outside the totals, transfers to and from
    /// them, and foreign money, which the balance counts at today's rate and a record at its own.
    var other: Minor { end - start - income + expense }
}

extension Book {
    /// The sums of the period between the balance before it and the balance after it, records dated ahead included,
    /// as they are in the income and expenses of the period.
    func result(in range: DateRange, now: Date = .now) -> PeriodResult {
        let inside = records.filter { range.contains($0.date) }
        let balances = totalBalances(before: [range.start, range.end])
        return PeriodResult(
            start: balances[0],
            income: inside.filter { $0.type == .income }.reduce(0) { $0 + inBase($1) },
            expense: inside.filter { $0.type == .expense }.reduce(0) { $0 + inBase($1) },
            end: balances[1],
            isAhead: inside.contains { $0.date >= now.endOfDay }
        )
    }
}

// MARK: - Filters

struct RecordFilter: Equatable {
    var range: DateRange = .everything
    /// Empty means all accounts.
    var accountIDs: Set<UUID> = []
    /// Empty means all categories. Parents include their subcategories.
    var categoryIDs: Set<UUID> = []
    var labelIDs: Set<UUID> = []
    var types: Set<RecordType> = []
    var text = ""
    /// A number in the text also finds records of that amount. A subscription feature; plain text search is free.
    var searchAmounts = true

    var isNarrowed: Bool {
        !accountIDs.isEmpty || !categoryIDs.isEmpty || !labelIDs.isEmpty || !types.isEmpty
    }
}

extension Book {
    /// Matching records, newest first.
    func records(matching filter: RecordFilter) -> [Record] {
        let categories = expandCategories(Array(filter.categoryIDs))
        let needle = filter.text.trimmingCharacters(in: .whitespaces).lowercased()
        // "450" or "1 500,5" also finds records of that exact amount, in any of their currencies.
        let amountNeedle = filter.searchAmounts ? Money.parse(needle).flatMap { $0 > 0 ? $0 : nil } : nil
        return records.filter { record in
            guard filter.range.contains(record.date) else { return false }
            if !filter.accountIDs.isEmpty,
               !filter.accountIDs.contains(record.accountID),
               !(record.toAccountID.map(filter.accountIDs.contains) ?? false) { return false }
            if !categories.isEmpty, !(record.categoryID.map(categories.contains) ?? false) { return false }
            if !filter.labelIDs.isEmpty, filter.labelIDs.isDisjoint(with: record.labelIDs) { return false }
            if !filter.types.isEmpty, !filter.types.contains(record.type) { return false }
            if !needle.isEmpty {
                let haystack = [record.note, record.payee, category(record.categoryID)?.name ?? ""]
                    .joined(separator: " ").lowercased()
                let amountMatches = amountNeedle.map { [record.amount, record.originalAmount, record.toAmount].contains($0) } ?? false
                if !haystack.contains(needle) && !amountMatches { return false }
            }
            return true
        }
        .sorted { $0.date > $1.date }
    }

    /// Records grouped by day, newest day first.
    func groupedByDay(_ records: [Record]) -> [(day: Date, records: [Record])] {
        let groups = Dictionary(grouping: records) { $0.date.startOfDay }
        return groups.keys.sorted(by: >).map { ($0, groups[$0]!.sorted { $0.date > $1.date }) }
    }

    /// Signed sum of a set of records in the base currency, transfers left out (they move money, not spend it).
    func net(_ records: [Record]) -> Minor {
        records.reduce(0) { sum, record in
            let value = inBase(record)
            switch record.type {
            case .expense: return sum - value
            case .income: return sum + value
            case .transfer: return sum
            }
        }
    }
}

// MARK: - Statistics

struct CategoryShare: Identifiable, Hashable {
    let category: Category?
    let amount: Minor
    let share: Double
    var id: UUID? { category?.id }
}

struct FlowPoint: Identifiable, Hashable {
    let start: Date
    let income: Minor
    let expense: Minor
    var id: Date { start }
}

struct BalancePoint: Identifiable, Hashable {
    let date: Date
    let balance: Minor
    var id: Date { date }
}

extension Book {
    /// Records that count in statistics: in the range, on counted accounts, not transfers.
    func statRecords(in range: DateRange, accounts ids: Set<UUID>? = nil) -> [Record] {
        let ids = ids ?? statsAccountIDs
        return records.filter { $0.type != .transfer && range.contains($0.date) && ids.contains($0.accountID) }
    }

    func total(_ type: RecordType, in range: DateRange, accounts ids: Set<UUID>? = nil) -> Minor {
        statRecords(in: range, accounts: ids).filter { $0.type == type }
            .reduce(0) { $0 + inBase($1) }
    }

    /// Spending (or income) by top-level category, largest first, shares adding up to 1.
    func structure(_ type: RecordType, in range: DateRange, accounts ids: Set<UUID>? = nil) -> [CategoryShare] {
        var sums: [UUID?: Minor] = [:]
        for record in statRecords(in: range, accounts: ids) where record.type == type {
            sums[rootCategory(record.categoryID)?.id, default: 0] += inBase(record)
        }
        let total = sums.values.reduce(0, +)
        guard total > 0 else { return [] }
        return sums.map { CategoryShare(category: category($0.key), amount: $0.value, share: Double($0.value) / Double(total)) }
            .sorted { $0.amount > $1.amount }
    }

    /// Income and expense per bucket (a day, or a month for a long period).
    func cashFlow(in period: Period, accounts ids: Set<UUID>? = nil) -> [FlowPoint] {
        let calendar = AppCalendar.current
        var range = period.range
        if period.mode == .all {
            guard let first = records.map(\.date).min() else { return [] }
            range = DateRange(start: first, end: .now)
        }
        let unit: Calendar.Component = period.flowsByMonth ? .month : .day
        var points: [FlowPoint] = []
        // Whole calendar months, also when the period starts in the middle of one.
        var cursor = unit == .month ? calendar.dateInterval(of: .month, for: range.start)?.start ?? range.start : range.start
        let counted = statRecords(in: range, accounts: ids)
        while cursor < range.end, points.count < 400 {
            let next = calendar.date(byAdding: unit, value: 1, to: cursor) ?? range.end
            let bucket = DateRange(start: cursor, end: next)
            let inBucket = counted.filter { bucket.contains($0.date) }
            points.append(FlowPoint(
                start: cursor,
                income: inBucket.filter { $0.type == .income }.reduce(0) { $0 + inBase($1) },
                expense: inBucket.filter { $0.type == .expense }.reduce(0) { $0 + inBase($1) }
            ))
            cursor = next
        }
        return points
    }

    /// End-of-day total balance through the period (up to today for the current one).
    func balanceTrend(in period: Period, accounts ids: Set<UUID>? = nil, now: Date = .now) -> [BalancePoint] {
        let calendar = AppCalendar.current
        var range = period.range
        if period.mode == .all {
            guard let first = records.map(\.date).min() else { return [] }
            range = DateRange(start: first.startOfDay, end: now.endOfDay)
        }
        let last = min(range.end, now.endOfDay)
        let unit: Calendar.Component = range.days > 120 ? .weekOfYear : .day
        var starts: [Date] = [], ends: [Date] = []
        var cursor = range.start
        while cursor < last, starts.count < 400 {
            let next = min(calendar.date(byAdding: unit, value: 1, to: cursor) ?? last, last)
            starts.append(cursor)
            ends.append(next)
            cursor = next
        }
        let balances = totalBalances(before: ends, accounts: ids)
        return zip(starts, balances).map { BalancePoint(date: $0, balance: $1) }
    }

    /// The counted balance before each of the dates, in one walk over the records
    /// (asking for every date separately walks them all again each time).
    func totalBalances(before dates: [Date], accounts ids: Set<UUID>? = nil) -> [Minor] {
        var totals = [Minor](repeating: 0, count: dates.count)
        let counted = ids ?? statsAccountIDs
        for account in accounts where counted.contains(account.id) {
            var sums = [Minor](repeating: account.initialBalance, count: dates.count)
            for record in records where record.accountID == account.id || record.toAccountID == account.id {
                let effect = effect(of: record, on: account.id)
                for index in dates.indices where record.date < dates[index] { sums[index] += effect }
            }
            for index in dates.indices { totals[index] += toBase(sums[index], account.currency) }
        }
        return totals
    }

    /// Change against the previous period of the same length, as Wallet's help describes it:
    /// (current − previous) ÷ |previous| × 100. Nil when the previous period is zero.
    static func change(current: Minor, previous: Minor) -> Double? {
        guard previous != 0 else { return nil }
        return Double(current - previous) / Double(abs(previous)) * 100
    }
}

// MARK: - Forecast

struct BalanceForecast: Equatable {
    /// The share of what is left that is suggested for goals; the rest stays as a cushion.
    static let savingsShare = 0.2

    /// The counted balance today.
    let now: Minor
    /// Loan instalments still due before the end of the period: zero or negative.
    let loans: Minor
    /// Planned payments still due before the end of the period, incomes minus expenses, all of them.
    let planned: Minor
    /// Records already made but dated after today, up to the end of the period, incomes minus expenses.
    let scheduled: Minor
    /// The part of the planned expenses that lies inside a running budget (a positive amount): the budget already covers it.
    let plannedInBudgets: Minor
    /// Money still to be paid back on debts the user owes, due before the end of the period: zero or negative.
    let debts: Minor
    /// Everyday spending (not planned payments, debts, loans or goal deposits) for the days that are left, at
    /// the pace of the last 30 days: zero or negative.
    let usual: Minor
    /// What the running budgets still hold for the rest of the period, planned payments inside them included: zero or negative.
    let budgets: Minor
    /// Spending that no budget covers, for the days that are left, at the same pace: zero or negative.
    let uncovered: Minor
    let daysLeft: Int

    /// Planned payments that no budget covers (signed: expenses are negative).
    var plannedOutside: Minor { planned + plannedInBudgets }
    /// Where the balance is heading if everyday spending goes on at its usual pace.
    var end: Minor { now + loans + planned + scheduled + debts + usual }
    /// What is left of the balance once every coming payment, debt, budget and the spending outside budgets is set aside.
    var remainder: Minor { now + loans + scheduled + debts + budgets + plannedOutside + uncovered }
    /// How much of the remainder to put aside for goals.
    var savings: Minor { remainder > 0 ? Minor((Double(remainder) * Self.savingsShare).rounded(.down)) : 0 }

    /// The part of the savings that falls on so many of the days left; the whole of it for that many or more.
    func savings(days: Int) -> Minor { days >= daysLeft ? savings : savings * Minor(days) / Minor(max(1, daysLeft)) }
}

extension Book {
    /// Where the counted balance is heading by the end of `range`, and how much of it can go to goals.
    /// Every obligation counts once: a planned payment is taken in full, and a budget only for what is left of it
    /// beyond the planned payments inside it, so "internet 100" in a budget and as a payment is 100, not 200.
    /// Money coming in outside the plans, and money lent out, is not counted on. Nil when the range is over.
    func forecast(to range: DateRange, accounts ids: Set<UUID>? = nil, now: Date = .now) -> BalanceForecast? {
        guard range.end > now, range.end != .distantFuture else { return nil }
        let ids = ids ?? statsAccountIDs
        let calendar = AppCalendar.current
        let today = now.startOfDay
        // From today, also for a period that starts later: the money is spent on the way to it too.
        let rest = DateRange(start: today, end: range.end)
        // Everything not yet recorded or skipped up to the end of the period, overdue payments included:
        // that money is still going to move.
        let due = DateRange(start: .distantPast, end: range.end)
        let running = budgets.filter { self.range(of: $0, at: now).contains(now) }

        var planned: Minor = 0
        var inBudgets: Minor = 0
        for payment in self.planned where payment.type != .transfer && ids.contains(payment.accountID) {
            let value = toBase(payment.amount, currency(of: payment.accountID)) * Minor(occurrences(of: payment, in: due).count)
            planned += payment.type == .income ? value : -value
            if payment.type == .expense,
               running.contains(where: { matches($0, .expense, account: payment.accountID, category: payment.categoryID, labels: payment.labelIDs) }) {
                inBudgets += value
            }
        }

        // A planned transfer between a counted account and one outside the statistics changes the balance as well.
        for payment in self.planned where payment.type == .transfer {
            let leaves = ids.contains(payment.accountID), arrives = payment.toAccountID.map(ids.contains) ?? false
            guard leaves != arrives else { continue }
            let value = toBase(payment.amount, currency(of: payment.accountID)) * Minor(occurrences(of: payment, in: due).count)
            planned += arrives ? value : -value
        }

        let loans = -loanPayments(in: due, accounts: ids)

        // Debts the user owes and has to pay back by the end of the period (overdue ones too).
        var debts: Minor = 0
        for debt in self.debts where debt.state == .active && debt.direction == .borrowed && ids.contains(debt.accountID) {
            guard let dueDate = debt.dueDate, dueDate < range.end else { continue }
            debts -= toBase(remaining(debt), currency(of: debt.accountID))
        }

        let days = rest.days
        let budgetsLeft = budgetReserve(until: range.end, now: now)

        let lookBack = DateRange(start: calendar.date(byAdding: .day, value: -30, to: today) ?? today, end: today)
        let spending = statRecords(in: lookBack, accounts: ids).filter {
            $0.type == .expense && $0.plannedPaymentID == nil && $0.debtID == nil && $0.loanID == nil && $0.goalID == nil
        }
        var usual: Minor = 0
        var uncovered: Minor = 0
        if let first = spending.map(\.date).min() {
            // A new user has less than 30 days of history: divide by the days that really passed.
            let span = Double(min(30, max(1, DateRange(start: first.startOfDay, end: today).days)))
            let outside = spending.filter { record in
                !running.contains { matches($0, record.type, account: record.accountID, category: record.categoryID, labels: record.labelIDs) }
            }
            let total = spending.reduce(Minor(0)) { $0 + inBase($1) }
            let outsideTotal = outside.reduce(Minor(0)) { $0 + inBase($1) }
            usual = -Minor((Double(total) / span * Double(days)).rounded())
            uncovered = -Minor((Double(outsideTotal) / span * Double(days)).rounded())
        }
        let balance = totalBalance(at: now.endOfDay, accounts: ids)
        let scheduled = totalBalance(at: range.end, accounts: ids) - balance
        return BalanceForecast(now: balance, loans: loans, planned: planned, scheduled: scheduled, plannedInBudgets: inBudgets,
                               debts: debts, usual: usual, budgets: -(budgetsLeft + inBudgets), uncovered: uncovered, daysLeft: days)
    }

    /// What the budgets that are running now still allow to be spent before `end`, not counting the
    /// planned payments inside them (those are taken separately). Never negative.
    /// A budget that lies wholly inside another one (same period) is skipped: its spending is already limited there.
    private func budgetReserve(until end: Date, now: Date) -> Minor {
        let daysLeft = DateRange(start: now.startOfDay, end: end).days
        let running = budgets.filter { range(of: $0, at: now).contains(now) }
        var total: Minor = 0
        for (index, budget) in running.enumerated() {
            let skipped = running.enumerated().contains { other in
                other.offset != index && other.element.period == budget.period
                    && covers(other.element, budget) && (!covers(budget, other.element) || other.offset < index)
            }
            if skipped { continue }
            let status = self.status(of: budget, at: now)
            let free = max(0, status.limit - status.spent - status.planned)
            let left = max(1, DateRange(start: now.startOfDay, end: status.range.end).days)
            switch budget.period {
            case .week, .month:
                // The rest of this week or month, and the same limit for the ones after it.
                total += free + laterReserve(of: budget, from: status.range.end, until: end)
            case .year, .once:
                // Spread evenly over what is left of the budget.
                total += Minor((Double(free) * min(1, Double(daysLeft) / Double(left))).rounded())
            }
        }
        return total
    }

    /// The limits of the coming periods of a repeating budget, the last one in proportion to its days,
    /// each without the planned payments inside it.
    private func laterReserve(of budget: Budget, from start: Date, until end: Date) -> Minor {
        guard start < end else { return 0 }
        let rest = DateRange(start: start, end: end)
        let due = planned
            .filter { matches(budget, $0.type, account: $0.accountID, category: $0.categoryID, labels: $0.labelIDs) }
            .flatMap { payment in
                let value = toBase(payment.amount, currency(of: payment.accountID))
                return occurrences(of: payment, in: rest).map { (date: $0, value: value) }
            }
        var total: Minor = 0
        var cursor = start
        while cursor < end {
            let whole = range(of: budget, at: cursor)
            guard whole.end > cursor else { break }
            let part = DateRange(start: cursor, end: min(whole.end, end))
            let limit = Minor((Double(budget.amount) * Double(part.days) / Double(max(1, whole.days))).rounded())
            total += max(0, limit - due.reduce(Minor(0)) { part.contains($1.date) ? $0 + $1.value : $0 })
            cursor = whole.end
        }
        return total
    }

    /// True when everything `narrow` counts is also counted by `broad`.
    private func covers(_ broad: Budget, _ narrow: Budget) -> Bool {
        let accounts = broad.accountIDs.isEmpty || (!narrow.accountIDs.isEmpty && Set(narrow.accountIDs).isSubset(of: Set(broad.accountIDs)))
        let categories = broad.categoryIDs.isEmpty
            || (!narrow.categoryIDs.isEmpty && expandCategories(narrow.categoryIDs).isSubset(of: expandCategories(broad.categoryIDs)))
        let labels = broad.labelIDs.isEmpty || (!narrow.labelIDs.isEmpty && Set(narrow.labelIDs).isSubset(of: Set(broad.labelIDs)))
        return accounts && categories && labels
    }
}

// MARK: - Budgets

struct BudgetStatus: Equatable {
    let range: DateRange
    let limit: Minor
    let spent: Minor
    /// Planned payments still due in the period.
    let planned: Minor
    /// The rest of the usual spending, from the average of the last three periods.
    let usual: Minor

    var remaining: Minor { limit - spent }
    /// What is left to spend once the planned payments of the period are paid: the plain number, no guessing.
    var freeAfterPlanned: Minor { limit - spent - planned }
    var predicted: Minor { spent + planned + usual }
    var expectedBalance: Minor { limit - predicted }
    var progress: Double { limit > 0 ? Double(spent) / Double(limit) : 0 }
}

extension Book {
    func range(of budget: Budget, at date: Date) -> DateRange {
        switch budget.period {
        case .week: return Period(mode: .week, anchor: date).range
        case .month: return Period(mode: .month, anchor: date).range
        case .year: return Period(mode: .year, anchor: date).range
        case .once:
            let start = (budget.start ?? date).startOfDay
            let endDay = (budget.end ?? date).startOfDay
            return DateRange(start: start, end: AppCalendar.current.date(byAdding: .day, value: 1, to: endDay) ?? endDay)
        }
    }

    func matches(_ budget: Budget, _ type: RecordType, account: UUID, category: UUID?, labels: [UUID]) -> Bool {
        guard type == .expense else { return false }
        if !budget.accountIDs.isEmpty, !budget.accountIDs.contains(account) { return false }
        if !budget.categoryIDs.isEmpty {
            guard let category, expandCategories(budget.categoryIDs).contains(category) else { return false }
        }
        if !budget.labelIDs.isEmpty, Set(budget.labelIDs).isDisjoint(with: labels) { return false }
        return true
    }

    func records(of budget: Budget, in range: DateRange) -> [Record] {
        // What the budget counts is worked out once, not for every record.
        let categories = budget.categoryIDs.isEmpty ? nil : expandCategories(budget.categoryIDs)
        let labels = Set(budget.labelIDs)
        return records.filter { record in
            guard record.type == .expense, range.contains(record.date) else { return false }
            if !budget.accountIDs.isEmpty, !budget.accountIDs.contains(record.accountID) { return false }
            if let categories {
                guard let category = record.categoryID, categories.contains(category) else { return false }
            }
            if !labels.isEmpty, labels.isDisjoint(with: record.labelIDs) { return false }
            return true
        }
        .sorted { $0.date > $1.date }
    }

    private func spent(_ records: [Record]) -> Minor {
        records.reduce(0) { $0 + inBase($1) }
    }

    func status(of budget: Budget, at now: Date = .now) -> BudgetStatus {
        let range = range(of: budget, at: now)
        let inPeriod = records(of: budget, in: range)
        let spentNow = spent(inPeriod)

        // Planned payments that fall in the rest of the period and are not recorded yet.
        // From the start of the period, so an overdue payment of this period still counts.
        let rest = DateRange(start: range.start, end: range.end)
        let plannedDue = planned
            .filter { matches(budget, $0.type, account: $0.accountID, category: $0.categoryID, labels: $0.labelIDs) }
            .reduce(Minor(0)) { sum, payment in
                sum + occurrences(of: payment, in: rest).count.toMinor * toBase(payment.amount, currency(of: payment.accountID))
            }

        // Usual spending: the average of the last three full periods without planned records,
        // spread over the part of the period that is left, minus what is already spent the same way.
        var usual: Minor = 0
        if budget.period != .once, range.contains(now) {
            let component: Calendar.Component = budget.period == .week ? .weekOfYear : (budget.period == .month ? .month : .year)
            let calendar = AppCalendar.current
            var totals: [Minor] = []
            for back in 1...3 {
                guard let anchor = calendar.date(byAdding: component, value: -back, to: now) else { continue }
                let previous = self.range(of: budget, at: anchor)
                let past = records(of: budget, in: previous).filter { $0.plannedPaymentID == nil }
                if !past.isEmpty { totals.append(spent(past)) }
            }
            if !totals.isEmpty {
                let average = totals.reduce(0, +) / Minor(totals.count)
                let left = Double(DateRange(start: now.startOfDay, end: range.end).days) / Double(range.days)
                let spentUsual = spent(inPeriod.filter { $0.plannedPaymentID == nil })
                usual = max(0, min(Minor(Double(average) * left), average - spentUsual))
            }
        }
        return BudgetStatus(range: range, limit: budget.amount, spent: spentNow, planned: plannedDue, usual: usual)
    }
}

private extension Int {
    var toMinor: Minor { Minor(self) }
}

// MARK: - Planned payments

/// One date of a planned payment and what became of it.
struct PlannedOccurrence: Identifiable {
    enum State: Equatable {
        case waiting, skipped
        case recorded(Record)
    }

    let payment: PlannedPayment
    let date: Date
    let state: State
    /// The one that "Записать" and "Пропустить" act on.
    let isNext: Bool

    var id: String { "\(payment.id).\(Int(date.timeIntervalSince1970))" }
}

extension Book {
    /// Date of occurrence number `index` (0 is the start). Months and years count from the start date,
    /// so a payment on the 31st lands on the last day of shorter months and returns to the 31st after them.
    func occurrence(_ index: Int, of payment: PlannedPayment) -> Date? {
        let calendar = AppCalendar.current
        let step = max(1, payment.repeatEvery) * index
        let date: Date?
        switch payment.repeatUnit {
        case .none: date = index == 0 ? payment.startDate : nil
        case .day: date = calendar.date(byAdding: .day, value: step, to: payment.startDate)
        case .week: date = calendar.date(byAdding: .weekOfYear, value: step, to: payment.startDate)
        case .month: date = calendar.date(byAdding: .month, value: step, to: payment.startDate)
        case .year: date = calendar.date(byAdding: .year, value: step, to: payment.startDate)
        }
        guard let date else { return nil }
        if let end = payment.endDate, date.startOfDay > end.startOfDay { return nil }
        return date
    }

    /// How many occurrences of `payment` fall before the day of `pivot`: they count as dealt with after its dates change.
    func occurrencesHandled(of payment: PlannedPayment, before pivot: Date) -> Int {
        var index = 0
        while index < 5000, let date = occurrence(index, of: payment), date.startOfDay < pivot.startOfDay { index += 1 }
        return index
    }

    /// The next occurrence not yet confirmed or skipped. Nil when the payment has finished.
    func nextDate(of payment: PlannedPayment) -> Date? {
        occurrence(payment.handled, of: payment)
    }

    /// Unhandled occurrences that fall in `range`.
    func occurrences(of payment: PlannedPayment, in range: DateRange) -> [Date] {
        var result: [Date] = []
        var index = payment.handled
        while let date = occurrence(index, of: payment), date < range.end, result.count < 400 {
            if date >= range.start { result.append(date) }
            index += 1
        }
        return result
    }

    /// Every occurrence in `range`, the recorded and skipped ones too, by date: what the payments calendar shows.
    func plannedOccurrences(in range: DateRange) -> [PlannedOccurrence] {
        let calendar = AppCalendar.current
        let byID = Dictionary(records.lazy.filter { $0.plannedPaymentID != nil }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var result: [PlannedOccurrence] = []
        for payment in planned {
            // A step is never longer than this many days, so the first index is at or before the range, not past it.
            let longest: Int = switch payment.repeatUnit {
            case .none, .day: 1
            case .week: 7
            case .month: 31
            case .year: 366
            }
            let days = calendar.dateComponents([.day], from: payment.startDate, to: range.start).day ?? 0
            var index = payment.repeatUnit == .none ? 0 : max(0, days / (longest * max(1, payment.repeatEvery)) - 1)
            while let date = occurrence(index, of: payment), date < range.end {
                if date >= range.start {
                    let state: PlannedOccurrence.State
                    if index >= payment.handled {
                        state = .waiting
                    } else if let record = byID[plannedRecordID(payment, on: date)]
                        ?? byID.values.first(where: { $0.plannedPaymentID == payment.id && calendar.isDate($0.date, equalTo: date, toGranularity: .minute) }) {
                        state = .recorded(record)
                    } else {
                        state = .skipped
                    }
                    result.append(PlannedOccurrence(payment: payment, date: date, state: state, isNext: index == payment.handled))
                }
                index += 1
            }
        }
        return result.sorted { ($0.date, $0.payment.name) < ($1.date, $1.payment.name) }
    }

    /// Planned spending among `occurrences` in the base currency; what was skipped does not count.
    func plannedSpending(_ occurrences: [PlannedOccurrence]) -> Minor {
        occurrences.reduce(Minor(0)) { sum, item in
            switch item.state {
            case .skipped: sum
            case .recorded(let record): record.type == .expense ? sum + inBase(record) : sum
            case .waiting: item.payment.type == .expense ? sum + toBase(item.payment.amount, currency(of: item.payment.accountID)) : sum
            }
        }
    }

    /// Payments whose next occurrence is today or earlier.
    func duePayments(now: Date = .now) -> [PlannedPayment] {
        let endOfToday = AppCalendar.current.date(byAdding: .day, value: 1, to: now.startOfDay) ?? now
        return planned.filter { payment in
            guard let next = nextDate(of: payment) else { return false }
            return next < endOfToday
        }
    }

    /// The record a planned payment makes for its next occurrence.
    func record(for payment: PlannedPayment, on date: Date) -> Record {
        // A transfer between currencies arrives converted at the current rate, not as the same number.
        var arrived: Minor?
        if payment.type == .transfer, let to = payment.toAccountID {
            let from = currency(of: payment.accountID), target = currency(of: to)
            if from != target { arrived = convert(payment.amount, from: from, to: target) }
        }
        // The same occurrence confirmed on two devices is one record; a date already used gets a fresh identifier.
        let derived = plannedRecordID(payment, on: date)
        let id = records.contains { $0.id == derived } ? UUID() : derived
        return Record(id: id, type: payment.type, amount: payment.amount, accountID: payment.accountID,
               toAccountID: payment.type == .transfer ? payment.toAccountID : nil, toAmount: arrived,
               categoryID: payment.type == .transfer ? nil : payment.categoryID,
               date: date, note: payment.note.isEmpty ? payment.name : payment.note, payee: payment.payee,
               labelIDs: payment.labelIDs, paymentType: payment.paymentType, plannedPaymentID: payment.id)
    }

    /// Records the next occurrence of a payment and moves it on. Confirming before the day comes dates the
    /// record today (it is being paid now), so it shows at once and not under a future date.
    mutating func confirm(_ paymentID: UUID, now: Date = .now) {
        guard let index = planned.firstIndex(where: { $0.id == paymentID }),
              let date = nextDate(of: planned[index]) else { return }
        var record = record(for: planned[index], on: date)
        if record.date > now { record.date = now }
        records.append(record)
        planned[index].handled += 1
    }

    /// The last occurrence that was recorded or skipped, and the record it made (nil for a skip).
    func lastHandled(of payment: PlannedPayment) -> (date: Date, record: Record?)? {
        guard payment.handled > 0, let date = occurrence(payment.handled - 1, of: payment) else { return nil }
        // By its identifier, so a record whose date was edited is still found; older records by their time.
        let derived = plannedRecordID(payment, on: date)
        let record = records.first { $0.id == derived }
            ?? records.first { $0.plannedPaymentID == payment.id && AppCalendar.current.isDate($0.date, equalTo: date, toGranularity: .minute) }
        return (date, record)
    }

    /// Takes back the last "Записать" or "Пропустить": the record goes and the payment is due again.
    mutating func undoLast(_ paymentID: UUID) {
        guard let index = planned.firstIndex(where: { $0.id == paymentID }),
              let last = lastHandled(of: planned[index]) else { return }
        if let record = last.record { records.removeAll { $0.id == record.id } }
        planned[index].handled -= 1
    }

    mutating func skip(_ paymentID: UUID) {
        guard let index = planned.firstIndex(where: { $0.id == paymentID }), nextDate(of: planned[index]) != nil else { return }
        planned[index].handled += 1
    }

    /// Confirms every automatic payment that is due. Safe to call any number of times.
    @discardableResult
    mutating func runAutoConfirm(now: Date = .now) -> Int {
        var made = 0
        for index in planned.indices where planned[index].autoConfirm {
            while let next = nextDate(of: planned[index]), next <= now, made < 1000 {
                confirm(planned[index].id)
                made += 1
            }
        }
        made += runLoanAutoPay(now: now)
        return made
    }
}

// MARK: - Goals

extension Book {
    /// The record for money that moved between an account and a goal. `moved` is in the base currency:
    /// positive went into the goal (an expense), negative came out of it (an income). Does nothing without an account.
    mutating func recordGoalMoney(_ moved: Minor, goal: Goal, accountID: UUID?, now: Date) {
        guard moved != 0, let accountID, account(accountID) != nil else { return }
        let kind: CategoryKind = moved > 0 ? .expense : .income
        let amount = convert(abs(moved), from: baseCurrency, to: currency(of: accountID))
        guard amount > 0 else { return }
        records.append(Record(type: moved > 0 ? .expense : .income, amount: amount, accountID: accountID,
                              categoryID: goalsCategoryID(kind), date: now,
                              note: moved > 0 ? tr("В цель: \(goal.name)") : tr("Из цели: \(goal.name)"), goalID: goal.id))
    }

    static func progress(of goal: Goal) -> Double {
        goal.target > 0 ? min(1, Double(goal.saved) / Double(goal.target)) : 0
    }

    /// How much to put aside each month to reach the goal by its date. Nil without a date or when reached.
    static func monthlyNeeded(for goal: Goal, now: Date = .now) -> Minor? {
        guard let date = goal.desiredDate, goal.saved < goal.target else { return nil }
        let months = AppCalendar.current.dateComponents([.month], from: now.startOfDay, to: date.startOfDay).month ?? 0
        let left = goal.target - goal.saved
        return months <= 0 ? left : Minor((Double(left) / Double(months)).rounded(.up))
    }
}

// MARK: - Debts

extension Book {
    /// The record type that moves money for the debt itself, and the one that pays it back.
    static func openingType(_ direction: DebtDirection) -> RecordType { direction == .lent ? .expense : .income }
    static func repaymentType(_ direction: DebtDirection) -> RecordType { direction == .lent ? .income : .expense }

    func repayments(of debt: Debt) -> [Record] {
        records.filter { $0.debtID == debt.id && $0.type == Book.repaymentType(debt.direction) }.sorted { $0.date > $1.date }
    }

    /// What came back, in the debt's currency: a repayment through an account in another currency is converted
    /// at the rate kept with its record, so a new rate does not change a debt in the base currency.
    func repaid(_ debt: Debt) -> Minor {
        let target = currency(of: debt.accountID)
        return repayments(of: debt).reduce(0) { sum, record in
            sum + (currency(of: record.accountID) == target ? record.amount : convert(inBase(record), from: baseCurrency, to: target))
        }
    }

    func remaining(_ debt: Debt) -> Minor {
        max(0, debt.amount - repaid(debt))
    }

    /// Debts whose person or note has `text` in it; all of them for an empty text.
    func debts(matching text: String) -> [Debt] {
        let needle = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard !needle.isEmpty else { return debts }
        return debts.filter { "\($0.person) \($0.note)".lowercased().contains(needle) }
    }

    /// What happens with `debts` in `range`, by date. A closed debt has no day to pay it back any more.
    func events(of debts: [Debt], in range: DateRange) -> [DebtEvent] {
        debts.flatMap { debt in
            var events = [DebtEvent(debt: debt, date: debt.date, kind: .opened)]
            if debt.state == .active, let due = debt.dueDate { events.append(DebtEvent(debt: debt, date: due, kind: .due)) }
            return events + repayments(of: debt).map { DebtEvent(debt: debt, date: $0.date, kind: .repaid($0)) }
        }
        .filter { range.contains($0.date) }
        .sorted { ($0.date, $0.debt.person) < ($1.date, $1.debt.person) }
    }
}

/// A day in the life of a debt.
struct DebtEvent: Identifiable {
    enum Kind: Equatable {
        case opened, due
        case repaid(Record)
    }

    let debt: Debt
    let date: Date
    let kind: Kind

    var id: String {
        switch kind {
        case .opened: "\(debt.id).opened"
        case .due: "\(debt.id).due"
        case .repaid(let record): "\(record.id)"
        }
    }
}


// MARK: - Year overview

/// One month of the overview table, in the base currency.
struct OverviewMonth: Identifiable {
    var id: Date { start }
    let start: Date
    let income: Minor
    /// Money that went out on debts: lent, or paid back, plus what is still owed and due in the month.
    let debts: Minor
    /// Loan payments made in the month, plus those still due by the schedule.
    let loans: Minor
    /// What the budgets set aside for the month.
    let budget: Minor

    /// What is left of the income after debts, loans and budgets. Nil while the month has no income at all:
    /// the loan payments and budgets are known, the earnings are not, so a "minus" would only be a guess.
    var free: Minor? { income > 0 ? income - debts - loans - budget : nil }
}

extension Book {
    /// What a budget sets aside for the month: a week budget counts by days, a year budget by twelfths,
    /// a one-off budget by the share of its dates that fall in the month.
    func budgetAmount(_ budget: Budget, in month: DateRange) -> Minor {
        switch budget.period {
        case .month: return budget.amount
        case .year: return budget.amount / 12
        case .week: return Minor((Double(budget.amount) * Double(month.days) / 7).rounded())
        case .once:
            // Whole days, the last one included, as in `range(of:at:)`: a one-day budget is one day long.
            guard budget.start != nil, budget.end != nil else { return 0 }
            let whole = range(of: budget, at: month.start)
            let start = whole.start, end = whole.end
            guard end > start else { return 0 }
            let from = max(start, month.start), to = min(end, month.end)
            guard to > from else { return 0 }
            let total = Double(DateRange(start: start, end: end).days)
            let inside = Double(DateRange(start: from, end: to).days)
            return Minor((Double(budget.amount) * inside / total).rounded())
        }
    }

    /// Whether a year has anything to show in the overview: income, debts or loan payments. Budgets alone do not count.
    func hasOverviewData(year: Int, accounts ids: Set<UUID>? = nil, now: Date = .now) -> Bool {
        overview(year: year, accounts: ids, now: now, extend: false).contains { $0.income > 0 || $0.debts > 0 || $0.loans > 0 }
    }

    /// The months of a year from January to December. With `extend`, carried on past December while a loan is
    /// still being paid; the overview screen instead shows the following years one at a time.
    func overview(year: Int, accounts ids: Set<UUID>? = nil, now: Date = .now, extend: Bool = true) -> [OverviewMonth] {
        let calendar = AppCalendar.current
        guard let first = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) else { return [] }
        var count = 12
        let currentYear = calendar.component(.year, from: now)
        let loans = allLoans.filter { ids == nil || ids!.contains($0.accountID) }
        let schedules = loans.map { ($0, summary(of: $0).schedule.filter { !$0.isPaid }) }
        if extend, year >= currentYear, let last = schedules.flatMap(\.1).map(\.date).max() {
            let months = calendar.dateComponents([.month], from: first, to: last).month ?? 0
            count = max(12, months + 1)
        }
        return (0..<count).compactMap { offset -> OverviewMonth? in
            guard let start = calendar.date(byAdding: .month, value: offset, to: first),
                  let interval = calendar.dateInterval(of: .month, for: start) else { return nil }
            let range = DateRange(start: interval.start, end: interval.end)
            var income: Minor = 0, debts: Minor = 0, loanPaid: Minor = 0
            for record in statRecords(in: range, accounts: ids) {
                let amount = inBase(record)
                switch (record.type, record.debtID != nil, record.loanID != nil) {
                case (.income, false, false): income += amount
                case (.expense, true, _): debts += amount
                case (.expense, false, true): loanPaid += amount
                default: break
                }
            }
            // A debt you owe, not yet paid back, counts in the month it is due, as a loan payment still to come does;
            // without a due date, in the month it was taken, and only there.
            for debt in self.debts where debt.state == .active && debt.direction == .borrowed {
                let when = debt.dueDate ?? debt.date
                guard range.contains(when), ids == nil || ids!.contains(debt.accountID) else { continue }
                debts += toBase(remaining(debt), currency(of: debt.accountID))
            }
            for (loan, installments) in schedules {
                for installment in installments where range.contains(installment.date) {
                    loanPaid += toBase(installment.payment, currency(of: loan.accountID))
                }
            }
            let budget = budgets.reduce(Minor(0)) { $0 + budgetAmount($1, in: DateRange(start: interval.start, end: interval.end)) }
            return OverviewMonth(start: interval.start, income: income, debts: debts, loans: loanPaid, budget: budget)
        }
    }
}
