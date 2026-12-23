import Foundation

/// A tile of the «Частые траты» card: an expense that is written down with one tap, or two when its amount varies.
struct FrequentExpense: Identifiable, Equatable {
    let id: String
    var name: String
    var icon: String
    var color: Int
    /// The amount to record at once. Nil when it is different every time.
    var amount: Minor?
    /// What was usually paid, from small to large.
    var usual: [Minor] = []
    var accountID: UUID
    var categoryID: UUID
    var payee = ""
    var note = ""
    var labelIDs: [UUID] = []
    var paymentType: PaymentType = .cash
    /// The user's own tile is a template; the others come from the records.
    var templateID: UUID?

    func record(_ amount: Minor, at date: Date = .now) -> Record {
        var record = Record(type: .expense, amount: amount, accountID: accountID, categoryID: categoryID, date: date)
        record.payee = payee
        record.note = note
        record.labelIDs = labelIDs
        record.paymentType = paymentType
        return record
    }

    /// Fills the record form when another amount has to be typed.
    var template: RecordTemplate {
        RecordTemplate(name: name, accountID: accountID, categoryID: categoryID, payee: payee, note: note,
                       labelIDs: labelIDs, paymentType: paymentType)
    }
}

extension Book {
    /// All of the user's own expenses, then the categories used most often in the last 90 days up to `limit` tiles.
    func frequentExpenses(limit: Int = 5, now: Date = .now) -> [FrequentExpense] {
        let accounts = sortedAccounts()
        guard let first = accounts.first else { return [] }
        let start = AppCalendar.current.date(byAdding: .day, value: -90, to: now) ?? now
        // Payments of plans, debts, loans and goals are entered from there.
        let recent = records.filter {
            $0.type == .expense && $0.date >= start && $0.date <= now && $0.categoryID != nil
                && $0.plannedPaymentID == nil && $0.debtID == nil && $0.loanID == nil && $0.goalID == nil
        }.sorted { $0.date > $1.date }
        let byCategory = Dictionary(grouping: recent) { $0.categoryID ?? UUID() }

        /// How often each amount was paid, in the currency of the account.
        func amounts(_ list: [Record], in currency: String) -> [(amount: Minor, count: Int)] {
            let same = list.filter { $0.originalAmount == nil && self.currency(of: $0.accountID) == currency }
            return Dictionary(grouping: same, by: \.amount).map { ($0.key, $0.value.count) }
                .sorted { ($0.count, $1.amount) > ($1.count, $0.amount) }
        }
        func usedAccount(_ list: [Record]) -> UUID {
            list.first { record in accounts.contains { $0.id == record.accountID } }?.accountID ?? first.id
        }

        var result: [FrequentExpense] = []
        for template in templates where template.type == .expense {
            guard let category = category(template.categoryID) else { continue }
            let list = byCategory[category.id] ?? []
            let account = accounts.first { $0.id == template.accountID }?.id ?? usedAccount(list)
            result.append(FrequentExpense(id: template.id.uuidString, name: template.name, icon: category.icon, color: category.color,
                                          amount: template.amount > 0 ? template.amount : nil,
                                          usual: amounts(list, in: currency(of: account)).prefix(6).map(\.amount).sorted(),
                                          accountID: account, categoryID: category.id, payee: template.payee, note: template.note,
                                          labelIDs: template.labelIDs, paymentType: template.paymentType, templateID: template.id))
        }

        let own = Set(result.map(\.categoryID))
        let often = byCategory.filter { !own.contains($0.key) && $0.value.count >= 2 }
            .sorted { ($0.value.count, $0.value[0].date) > ($1.value.count, $1.value[0].date) }
        for (id, list) in often {
            guard result.count < limit else { break }
            guard let category = category(id) else { continue }
            let account = usedAccount(list)
            let paid = amounts(list, in: currency(of: account))
            // One amount in most of the records: it is the price, no need to ask.
            let fixed = paid.first.flatMap { $0.count >= 2 && $0.count * 10 >= list.count * 6 ? $0.amount : nil }
            let last = list.first { fixed == nil || $0.amount == fixed }
            result.append(FrequentExpense(id: id.uuidString, name: category.name, icon: category.icon, color: category.color, amount: fixed,
                                          usual: paid.prefix(6).map(\.amount).sorted(), accountID: account, categoryID: id,
                                          payee: fixed == nil ? "" : last?.payee ?? "", paymentType: last?.paymentType ?? .cash))
        }
        return result
    }
}

extension DashboardWidget {
    /// The blocks of Home with «Частые траты» in its place. That place is kept on the device and not in the book:
    /// older builds and Android could not read a file with a block they do not know.
    static func home(_ saved: [DashboardWidget], frequentAt place: Int) -> [DashboardWidget] {
        var list = saved.filter { $0 != .frequent }
        if place >= 0 { list.insert(.frequent, at: min(place, list.count)) }
        return list
    }
}
