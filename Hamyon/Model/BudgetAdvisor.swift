import Foundation

// "Бюджет по моим тратам": monthly budgets suggested from the last three full months of spending.
// Everything is worked out on the device from the records.

/// How tight the suggested budgets are. Only categories that are not marked essential are cut, and
/// what is already planned (rent, internet) is never cut.
enum BudgetMode: String, CaseIterable, Identifiable {
    case usual, thrifty, strict

    var id: String { rawValue }

    var title: String {
        switch self {
        case .usual: tr("Как обычно")
        case .thrifty: tr("Экономнее")
        case .strict: tr("Строго")
        }
    }

    var hint: String {
        switch self {
        case .usual: tr("Лимиты по вашим обычным тратам.")
        case .thrifty: tr("На 10 % меньше там, где траты не обязательные.")
        case .strict: tr("На 20 % меньше там, где траты не обязательные.")
        }
    }

    var cut: Double {
        switch self {
        case .usual: 0
        case .thrifty: 0.1
        case .strict: 0.2
        }
    }
}

struct BudgetSuggestion: Identifiable, Equatable {
    /// The top category, or `BudgetAdvice.restID` for the small categories gathered together.
    let id: UUID
    let name: String
    let categoryIDs: [UUID]
    /// What is usually spent in a month, in the base currency.
    let typical: Minor
    /// Planned payments of these categories, per month.
    let planned: Minor
    /// A monthly budget for exactly these categories that exists already.
    let existingID: UUID?
    let existingAmount: Minor?
    let essentialByDefault: Bool
    /// The name of a wider monthly budget these spendings already count in: a budget of their own would count them twice.
    var coveredBy: String? = nil

    /// Whether there is anything a tighter mode could take off: planned payments are never cut.
    var canBeCut: Bool { max(planned, typical) > planned }

    /// The limit to offer: the planned part in full, the rest cut when the mode asks and the category is not essential.
    func amount(_ mode: BudgetMode, essential: Bool) -> Minor {
        let base = max(planned, typical)
        let cut = essential ? 0 : mode.cut
        let value = planned + Minor((Double(base - planned) * (1 - cut)).rounded())
        return BudgetAdvice.roundedUp(value)
    }
}

struct BudgetAdvice: Equatable {
    /// How many full months the numbers come from: 0 means there is nothing to go on, below 3 the advice is rough.
    let months: Int
    let items: [BudgetSuggestion]
    /// The usual monthly income, 0 when there is none to speak of.
    let income: Minor

    static let restID = UUID.derived("budget-advice/rest")
    static var restName: String { tr("Остальное") }
    /// It may have been made while the app was in another language.
    static func isRest(_ name: String) -> Bool { spellings("Остальное").contains(name) }
    /// A category below this share of all spending does not get a budget of its own.
    static let smallShare = 0.03

    /// Up to a round number: a budget of 1 180 is offered as 1 200.
    static func roundedUp(_ value: Minor) -> Minor {
        guard value > 0 else { return 0 }
        let step: Minor
        switch value {
        case ..<100_00: step = 5_00
        case ..<1_000_00: step = 50_00
        case ..<5_000_00: step = 100_00
        default: step = 500_00
        }
        return (value + step - 1) / step * step
    }

    static func median(_ values: [Minor]) -> Minor {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
    }
}

/// An older monthly budget that would count the same spending as the new ones.
struct OverlappingBudget: Identifiable, Equatable {
    let budget: Budget
    /// Everything it counts is covered by the new budgets, so removing it loses nothing.
    let whollyReplaced: Bool
    var id: UUID { budget.id }
}

extension Book {
    /// The monthly category budgets that share categories with the chosen suggestions, except those being updated.
    /// Budgets over all spending (no categories) and weekly, yearly or one-off ones are left alone.
    func budgetsOverlapping(_ chosen: [BudgetSuggestion]) -> [OverlappingBudget] {
        let covered = expandCategories(chosen.flatMap(\.categoryIDs))
        let updated = Set(chosen.compactMap(\.existingID))
        return budgets.compactMap { budget in
            guard budget.period == .month, !budget.categoryIDs.isEmpty, !updated.contains(budget.id) else { return nil }
            let counted = expandCategories(budget.categoryIDs)
            guard !counted.isDisjoint(with: covered) else { return nil }
            return OverlappingBudget(budget: budget, whollyReplaced: counted.isSubset(of: covered))
        }
    }

    /// Everyday spending: goal deposits, debt repayments and loan payments are not what a budget is about.
    private var everydayExpenses: [Record] {
        records.filter { $0.type == .expense && $0.goalID == nil && $0.debtID == nil && $0.loanID == nil }
    }

    /// The last full months (at most three, newest first) the records cover.
    private func advisedMonths(now: Date) -> [DateRange] {
        let calendar = AppCalendar.current
        guard let first = everydayExpenses.map(\.date).min() else { return [] }
        return (1...3).compactMap { back -> DateRange? in
            guard let anchor = calendar.date(byAdding: .month, value: -back, to: now),
                  let month = calendar.dateInterval(of: .month, for: anchor),
                  // The records have to reach the start of the month, give or take a week.
                  let slack = calendar.date(byAdding: .day, value: 7, to: month.start), first < slack else { return nil }
            return DateRange(start: month.start, end: month.end)
        }
    }

    /// What a planned payment costs in an average month.
    private func monthlyValue(_ payment: PlannedPayment) -> Minor {
        let amount = Double(toBase(payment.amount, currency(of: payment.accountID)))
        let every = Double(max(1, payment.repeatEvery))
        switch payment.repeatUnit {
        case .none: return 0
        case .day: return Minor((amount * 365 / 12 / every).rounded())
        case .week: return Minor((amount * 52 / 12 / every).rounded())
        case .month: return Minor((amount / every).rounded())
        case .year: return Minor((amount / 12 / every).rounded())
        }
    }

    /// The usual monthly spending for a budget's filters. Nil while there is no full month to go on.
    func typicalSpending(categoryIDs: [UUID], accountIDs: [UUID] = [], labelIDs: [UUID] = [], now: Date = .now) -> Minor? {
        let months = advisedMonths(now: now)
        guard !months.isEmpty else { return nil }
        let filter = Budget(name: "", amount: 0, categoryIDs: categoryIDs, accountIDs: accountIDs, labelIDs: labelIDs)
        let matching = everydayExpenses.filter {
            matches(filter, $0.type, account: $0.accountID, category: $0.categoryID, labels: $0.labelIDs)
        }
        let totals = months.map { month in
            matching.filter { month.contains($0.date) }.reduce(Minor(0)) { $0 + inBase($1) }
        }
        let value = BudgetAdvice.median(totals)
        return value > 0 ? value : nil
    }

    func budgetAdvice(now: Date = .now) -> BudgetAdvice {
        let months = advisedMonths(now: now)
        guard !months.isEmpty else { return BudgetAdvice(months: 0, items: [], income: 0) }

        // Spending per top category and month.
        var byCategory: [UUID: [Minor]] = [:]
        let expenses = everydayExpenses
        for (index, month) in months.enumerated() {
            for record in expenses where month.contains(record.date) {
                guard let root = rootCategory(record.categoryID) else { continue }
                byCategory[root.id, default: Array(repeating: 0, count: months.count)][index] += inBase(record)
            }
        }
        var plannedBy: [UUID: Minor] = [:]
        for payment in planned where payment.type == .expense && nextDate(of: payment) != nil {
            guard let root = rootCategory(payment.categoryID) else { continue }
            plannedBy[root.id, default: 0] += monthlyValue(payment)
        }

        let essentialIDs = Set(["Жильё", "Связь и интернет", "Здоровье", "Финансовые расходы"].map {
            DefaultData.categoryID($0, kind: .expense)
        })

        let roots = topCategories(.expense).filter { byCategory[$0.id] != nil || (plannedBy[$0.id] ?? 0) > 0 }
        let bases = roots.map { max(plannedBy[$0.id] ?? 0, BudgetAdvice.median(byCategory[$0.id] ?? [])) }
        let total = bases.reduce(0, +)

        var items: [BudgetSuggestion] = []
        var restIDs: [UUID] = []
        var restTypical: Minor = 0
        for (category, base) in zip(roots, bases) {
            let ids = [category.id] + children(of: category.id).map(\.id)
            let planned = plannedBy[category.id] ?? 0
            if base == 0 || Double(base) < Double(total) * BudgetAdvice.smallShare {
                // Rare or small: its average goes to the common budget.
                let values = byCategory[category.id] ?? []
                restTypical += max(planned, values.reduce(0, +) / Minor(months.count))
                restIDs += ids
                continue
            }
            let existing = budgets.first {
                $0.period == .month && $0.accountIDs.isEmpty && $0.labelIDs.isEmpty && !$0.categoryIDs.isEmpty
                    && expandCategories($0.categoryIDs) == expandCategories([category.id])
            }
            // A monthly budget of several categories that already includes this one.
            let wider = existing == nil ? budgets.first {
                $0.period == .month && $0.accountIDs.isEmpty && $0.labelIDs.isEmpty && !$0.categoryIDs.isEmpty
                    && expandCategories($0.categoryIDs).contains(category.id)
            } : nil
            items.append(BudgetSuggestion(id: category.id, name: category.name, categoryIDs: ids,
                                          typical: BudgetAdvice.median(byCategory[category.id] ?? []), planned: planned,
                                          existingID: existing?.id, existingAmount: existing?.amount,
                                          essentialByDefault: essentialIDs.contains(category.id) || planned * 2 >= base,
                                          coveredBy: wider?.name))
        }
        items.sort { max($0.planned, $0.typical) > max($1.planned, $1.typical) }

        if restTypical > 0 {
            let existing = budgets.first { $0.period == .month && BudgetAdvice.isRest($0.name) }
            items.append(BudgetSuggestion(id: BudgetAdvice.restID, name: BudgetAdvice.restName, categoryIDs: restIDs,
                                          typical: restTypical, planned: 0, existingID: existing?.id,
                                          existingAmount: existing?.amount, essentialByDefault: false))
        }

        let incomes = months.map { month in
            records.filter { $0.type == .income && $0.goalID == nil && $0.debtID == nil && $0.loanID == nil && month.contains($0.date) }
                .reduce(Minor(0)) { $0 + inBase($1) }
        }
        return BudgetAdvice(months: months.count, items: items, income: BudgetAdvice.median(incomes))
    }
}
