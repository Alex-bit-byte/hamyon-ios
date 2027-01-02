import Foundation

// What follows from changing or deleting something by hand: the debt, goal or loan behind a record,
// the budgets that counted only by what is gone, and the words the confirmation uses for it.

extension Book {
    /// The note of an extra loan payment starts with this.
    static var extraPaymentNote: String { tr("Досрочный платёж") }
    /// The note may have been written while the app was in another language.
    static func isExtraPayment(note: String) -> Bool { spellings("Досрочный платёж").contains(where: note.hasPrefix) }

    /// Brings debts, goals and loans in step with their records after records were changed or deleted.
    /// `old` is the book before the change.
    mutating func settle(changesFrom old: Book, now: Date = .now) {
        func linked(_ book: Book) -> [UUID: Record] {
            Dictionary(book.records.filter { $0.debtID != nil || $0.goalID != nil || $0.loanID != nil }.map { ($0.id, $0) },
                       uniquingKeysWith: { first, _ in first })
        }
        let before = linked(old), after = linked(self), moment = now
        var debtIDs = Set(zip(old.debts, debts).filter { $0 != $1 }.map(\.1.id))
        var goalMoves: [UUID: Minor] = [:]
        // The same record deleted on two devices takes its money out of the goal once: the deposits get the same identifier.
        var goalGone: [UUID: [GoalEntry]] = [:]
        for id in Set(before.keys).union(after.keys) where before[id] != after[id] {
            let was = before[id], now = after[id]
            debtIDs.formUnion([was?.debtID, now?.debtID].compactMap { $0 })
            if let was, let goal = was.goalID {
                let share = goalShare(of: was, in: goal, exact: now == nil)
                goalMoves[goal, default: 0] -= share
                if now == nil { goalGone[goal, default: []].append(GoalEntry(id: UUID.derived(id, "goal.gone"), date: moment, amount: -share)) }
            }
            if var now, let goal = now.goalID {
                // An account in another currency takes that currency's rate, which is filled in after this.
                if let was, currency(of: was.accountID) != currency(of: now.accountID) { now.rate = nil }
                goalMoves[goal, default: 0] += goalShare(of: now, in: goal, exact: false)
            }
            if let was, let loan = was.loanID { settleLoan(loan, was: was, now: now) }
        }
        for (id, moved) in goalMoves where moved != 0 {
            guard let index = goals.firstIndex(where: { $0.id == id }) else { continue }
            goals[index].saved = max(0, goals[index].saved + moved)
            let known = Set((goals[index].deposits ?? []).map(\.id))
            let gone = (goalGone[id] ?? []).filter { !known.contains($0.id) && $0.amount != 0 }
            if !gone.isEmpty { goals[index].deposits = (goals[index].deposits ?? []) + gone.sorted { $0.id.uuidString < $1.id.uuidString } }
            goals[index].recordDeposit(now: now)
            if goals[index].state == .reached, goals[index].saved > 0 { goals[index].state = .active }
        }
        for id in debtIDs { settleDebt(id, old: old) }
        // A payment that was taken back would be recorded again at the next launch: it waits for a confirmation instead.
        for index in (loans ?? []).indices {
            guard let loan = loans?[index], loan.autoPay, let earlier = old.loan(loan.id), loan.handled < earlier.handled,
                  let next = summary(of: loan).nextInstallment, next.date <= now else { continue }
            loans?[index].autoPay = false
        }
    }

    /// Reopens a closed debt when less of it is repaid than before, closes an open one when nothing is left.
    /// A debt closed by hand stays closed while its repayments do not shrink.
    private mutating func settleDebt(_ id: UUID, old: Book) {
        guard let index = debts.firstIndex(where: { $0.id == id }), let earlier = old.debts.first(where: { $0.id == id }) else { return }
        let left = remaining(debts[index])
        if debts[index].state == .closed, left > 0, repaid(debts[index]) < old.repaid(earlier) || debts[index].amount > earlier.amount {
            debts[index].setState(.active)
        } else if debts[index].state == .active, left == 0, old.remaining(earlier) > 0 {
            debts[index].setState(.closed, at: repayments(of: debts[index]).first?.date ?? .now)
        }
    }

    /// What a record put into its goal (negative: took out), in the base currency.
    /// `exact` looks up the deposit it made, so a rounded conversion leaves nothing behind.
    private func goalShare(of record: Record, in goalID: UUID, exact: Bool) -> Minor {
        let worth: Minor
        switch record.type {
        case .expense: worth = inBase(record)
        case .income: worth = -inBase(record)
        case .transfer: return 0
        }
        let code = currency(of: record.accountID)
        guard exact, code != baseCurrency, let deposits = goals.first(where: { $0.id == goalID })?.deposits else { return worth }
        let slack = Money.minor(rate(code) / 100) + 1
        return deposits.first { abs($0.amount - worth) <= slack }?.amount ?? worth
    }

    private mutating func settleLoan(_ id: UUID, was: Record, now: Record?) {
        guard was.type == .expense, let index = loans?.firstIndex(where: { $0.id == id }), var loan = loans?[index] else { return }
        if let extra = loan.extras.firstIndex(where: { $0.amount == was.amount && $0.date == was.date }) {
            if let now {
                guard now.type == .expense, currency(of: now.accountID) == currency(of: loan.accountID) else { return }
                loan.extras[extra].amount = now.amount
                loan.extras[extra].date = now.date
            } else {
                loan.extras.remove(at: extra)
            }
        } else if now == nil, !Book.isExtraPayment(note: was.note) {
            loan.setHandled(loan.handled - 1)
        }
        loans?[index] = loan
    }
}

extension Loan {
    /// Sets how many payments are made; extra payments never stand after a payment that is not made yet.
    mutating func setHandled(_ count: Int) {
        handled = max(0, count)
        for index in extras.indices { extras[index].afterPayments = extras[index].afterPayments.map { min($0, handled) } }
    }
}

// MARK: - Budgets

extension Book {
    /// Budgets that count only by the given categories, accounts or labels. An empty list means "everything",
    /// so without them such a budget would start counting all spending.
    func budgetsOnly(by ids: Set<UUID>) -> [Budget] {
        budgets.filter { budget in
            [budget.categoryIDs, budget.accountIDs, budget.labelIDs].contains { !$0.isEmpty && ids.isSuperset(of: $0) }
        }
    }

    /// Takes deleted categories, accounts or labels out of the budgets; a budget left without its only filter goes too.
    mutating func removeFromBudgets(_ ids: Set<UUID>) {
        let gone = Set(budgetsOnly(by: ids).map(\.id))
        budgets.removeAll { gone.contains($0.id) }
        for index in budgets.indices {
            budgets[index].categoryIDs.removeAll(where: ids.contains)
            budgets[index].accountIDs.removeAll(where: ids.contains)
            budgets[index].labelIDs.removeAll(where: ids.contains)
        }
    }

    /// A category together with its subcategories.
    func withChildren(_ category: UUID) -> Set<UUID> { Set([category] + children(of: category).map(\.id)) }
}

// MARK: - Words for the confirmations

extension Book {
    /// " Удалятся и бюджеты…" for a confirmation, or nothing.
    func budgetsNote(removing ids: Set<UUID>) -> String {
        let names = budgetsOnly(by: ids).map { "«\($0.name)»" }
        return names.isEmpty ? "" : " " + tr("Удалятся и бюджеты, которые считали только это: \(names.joined(separator: ", ")).")
    }

    /// What deleting records changes besides the balance.
    func deletionNote(for ids: Set<UUID>) -> String {
        var after = self
        after.records.removeAll { ids.contains($0.id) }
        after.settle(changesFrom: self)
        var parts: [String] = []
        for goal in goals where after.goals.first(where: { $0.id == goal.id })?.saved != goal.saved {
            parts.append(tr("Накопленное в цели «\(goal.name)» пересчитается."))
        }
        for debt in debts where after.debts.first(where: { $0.id == debt.id })?.state != debt.state {
            parts.append(tr("Долг «\(debt.person)» снова откроется."))
        }
        for loan in allLoans {
            guard let changed = after.loan(loan.id), changed != loan else { continue }
            parts.append(tr("Кредит «\(loan.name)» пересчитается.") + (changed.autoPay == loan.autoPay ? "" : " " + tr("Списание по нему перестанет быть автоматическим.")))
        }
        return parts.isEmpty ? "" : " " + parts.joined(separator: " ")
    }

    /// Everything that goes together with an account.
    func deletionMessage(account id: UUID) -> String {
        let all = records.filter { $0.accountID == id || $0.toAccountID == id }
        let transfers = all.filter { $0.type == .transfer && $0.toAccountID != nil && $0.toAccountID != $0.accountID }.count
        let count = all.count - transfers
        let others = [(tr("плановые платежи"), planned.filter { $0.accountID == id || $0.toAccountID == id }.count),
                      (tr("долги"), debts.filter { $0.accountID == id }.count),
                      (tr("кредиты"), allLoans.filter { $0.accountID == id }.count)].filter { $0.1 > 0 }
        var parts: [String] = []
        if count > 0 { parts.append(tr("Вместе со счётом удалятся его записи: \(count).")) }
        if !others.isEmpty { parts.append(tr("Удалятся \(others.map { "\($0.0) (\($0.1))" }.joined(separator: ", ")).")) }
        if transfers > 0 { parts.append(tr("Переводы на другие счета и с них (\(transfers)) останутся там доходом или расходом, остатки этих счетов не изменятся.")) }
        if parts.isEmpty { parts.append(tr("Записей по счёту нет.")) }
        return parts.joined(separator: " ") + budgetsNote(removing: [id]) + " " + tr("Перед удалением сохранится копия данных: «Настройки» → «Данные».")
    }
}
