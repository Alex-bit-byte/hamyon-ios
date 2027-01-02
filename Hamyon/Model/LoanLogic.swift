import Foundation

/// One payment of a loan's schedule.
struct LoanInstallment: Identifiable, Hashable {
    /// 0 for the first payment.
    let index: Int
    let date: Date
    let payment: Minor
    /// The part that repays the debt.
    let principal: Minor
    let interest: Minor
    /// What is left to repay after this payment.
    let balanceAfter: Minor
    var isPaid: Bool

    var id: Int { index }
}

struct LoanSummary {
    let schedule: [LoanInstallment]
    var nextInstallment: LoanInstallment? { schedule.first { !$0.isPaid } }
    /// What is left of the debt now.
    let remaining: Minor
    let paidPrincipal: Minor
    let paidInterest: Minor
    /// Interest still to come.
    let interestLeft: Minor
    /// All the interest over the life of the loan.
    var overpayment: Minor { paidInterest + interestLeft }
    var paymentsLeft: Int { schedule.filter { !$0.isPaid }.count }
    var progress: Double {
        let total = paidPrincipal + remaining
        return total > 0 ? Double(paidPrincipal) / Double(total) : 0
    }
}

enum LoanMath {
    /// The schedule for the terms alone, before anything is paid. Used by the form for its preview.
    static func schedule(principal: Minor, annualRate: Decimal, termMonths: Int, scheme: LoanScheme,
                         firstPayment: Date, extras: [LoanExtraPayment] = [], handled: Int = 0,
                         fixedPayment: Minor? = nil) -> [LoanInstallment] {
        guard principal > 0, termMonths > 0 else { return [] }
        let calendar = AppCalendar.current
        let monthly = annualRate / 100 / 12
        var balance = Decimal(principal)
        var result: [LoanInstallment] = []
        var pendingExtras = extras.sorted { $0.date < $1.date }
        /// The balance and months at the last restart: the payment is worked out again whenever an extra payment lands.
        var anchorBalance = balance
        var anchorMonths = termMonths

        func annuity(_ balance: Decimal, _ months: Int) -> Decimal {
            // The bank's own payment, when the user gave it, replaces the calculated one.
            if let fixedPayment { return Decimal(fixedPayment) }
            if monthly == 0 { return whole(balance / Decimal(months)) }
            let growth = pow(1 + monthly, months)
            return whole(balance * monthly * growth / (growth - 1))
        }
        var equalPayment = scheme == .annuity ? annuity(balance, termMonths) : 0

        for index in 0..<termMonths {
            let date = calendar.date(byAdding: .month, value: index, to: firstPayment) ?? firstPayment
            // Extra payments made before this one lower the balance and restart the calculation.
            var restarted = false
            // One made after a payment that was recorded early does not touch that payment.
            while let next = pendingExtras.firstIndex(where: { $0.date <= date && ($0.afterPayments ?? 0) <= index }) {
                balance = max(0, balance - Decimal(pendingExtras.remove(at: next).amount))
                restarted = true
            }
            if balance <= 0 { break }
            if restarted {
                anchorBalance = balance
                anchorMonths = termMonths - index
                if scheme == .annuity { equalPayment = annuity(balance, anchorMonths) }
            }

            let interest = whole(balance * monthly)
            let monthsLeft = termMonths - index
            var principalPart: Decimal
            switch scheme {
            case .annuity:
                principalPart = equalPayment - interest
                if fixedPayment != nil { principalPart = max(0, principalPart) }
            case .differentiated:
                principalPart = whole(anchorBalance / Decimal(max(1, anchorMonths)))
            }
            // The last payment (or one that would overshoot) closes the loan.
            if monthsLeft == 1 || principalPart >= balance || (fixedPayment == nil && principalPart < 0) { principalPart = balance }
            balance -= principalPart
            let principalMinor = Minor(truncating: principalPart as NSDecimalNumber)
            let interestMinor = Minor(truncating: interest as NSDecimalNumber)
            result.append(LoanInstallment(index: index, date: date, payment: principalMinor + interestMinor,
                                          principal: principalMinor, interest: interestMinor,
                                          balanceAfter: Minor(truncating: balance as NSDecimalNumber), isPaid: index < handled))
        }
        return result
    }

    private static func whole(_ value: Decimal) -> Decimal {
        var input = value
        var output = Decimal()
        NSDecimalRound(&output, &input, 0, .plain)
        return output
    }

    private static func pow(_ base: Decimal, _ exponent: Int) -> Decimal {
        var result: Decimal = 1
        for _ in 0..<max(0, exponent) { result *= base }
        return result
    }
}

extension Book {
    var allLoans: [Loan] { loans ?? [] }

    func loan(_ id: UUID) -> Loan? { allLoans.first { $0.id == id } }

    func summary(of loan: Loan) -> LoanSummary {
        let schedule = LoanMath.schedule(principal: loan.principal, annualRate: loan.annualRate, termMonths: loan.termMonths,
                                         scheme: loan.scheme, firstPayment: loan.firstPayment, extras: loan.extras, handled: loan.handled,
                                         fixedPayment: loan.scheme == .annuity ? loan.customPayment : nil)
        let paid = schedule.filter(\.isPaid)
        let extrasPaid = loan.extras.reduce(Minor(0)) { $0 + $1.amount }
        let paidPrincipal = paid.reduce(Minor(0)) { $0 + $1.principal } + extrasPaid
        // Every extra payment counts at once, also one made while an earlier payment is overdue:
        // the schedule takes it off only before the payment after it.
        let remaining = schedule.contains { !$0.isPaid } ? max(0, loan.principal - paidPrincipal) : 0
        return LoanSummary(
            schedule: schedule,
            remaining: remaining,
            paidPrincipal: paidPrincipal,
            paidInterest: paid.reduce(Minor(0)) { $0 + $1.interest },
            interestLeft: schedule.filter { !$0.isPaid }.reduce(Minor(0)) { $0 + $1.interest }
        )
    }

    /// Loans with a payment due today or earlier.
    func dueLoans(now: Date = .now) -> [(loan: Loan, installment: LoanInstallment)] {
        let endOfToday = AppCalendar.current.date(byAdding: .day, value: 1, to: now.startOfDay) ?? now
        return allLoans.compactMap { loan in
            guard let next = summary(of: loan).nextInstallment, next.date < endOfToday else { return nil }
            return (loan, next)
        }
    }

    /// Unpaid payments of all loans inside a range, in the base currency: planned money going out.
    func loanPayments(in range: DateRange, accounts ids: Set<UUID>) -> Minor {
        var total: Minor = 0
        for loan in allLoans where ids.contains(loan.accountID) {
            for installment in summary(of: loan).schedule where !installment.isPaid && range.contains(installment.date) {
                total += toBase(installment.payment, currency(of: loan.accountID))
            }
        }
        return total
    }

    /// The record for paying one installment.
    func paymentRecord(for loan: Loan, installment: LoanInstallment, on date: Date = .now) -> Record {
        let category = debtsCategoryID(.expense)
        // The same payment recorded on two devices is one record; a number already used gets a fresh identifier.
        let derived = loanRecordID(loan, installment: installment.index)
        let id = records.contains { $0.id == derived } ? UUID() : derived
        return Record(id: id, type: .expense, amount: installment.payment, accountID: loan.accountID, categoryID: category,
                      date: date, note: tr("Платёж по кредиту: \(loan.name)"), payee: loan.lender, loanID: loan.id)
    }
}

extension Book {
    /// Records every payment of a loan with automatic payment that has come due, each on its own date.
    @discardableResult
    mutating func runLoanAutoPay(now: Date = .now) -> Int {
        guard var all = loans else { return 0 }
        var made = 0
        for index in all.indices where all[index].autoPay {
            while let next = summary(of: all[index]).nextInstallment, next.date <= now, made < 1000 {
                records.append(paymentRecord(for: all[index], installment: next, on: next.date))
                all[index].handled += 1
                loans = all
                made += 1
            }
        }
        return made
    }
}

extension LoanMath {
    /// Payments dated before today: for a loan taken earlier they were made outside the app.
    static func pastPayments(firstPayment: Date, termMonths: Int, now: Date = .now) -> Int {
        let today = now.startOfDay
        return (0..<max(1, termMonths)).filter {
            (AppCalendar.current.date(byAdding: .month, value: $0, to: firstPayment) ?? now) < today
        }.count
    }

    /// The first payment worked out from the terms alone: the number the form offers.
    static func calculatedPayment(principal: Minor, annualRate: Decimal, termMonths: Int, scheme: LoanScheme, firstPayment: Date) -> Minor? {
        schedule(principal: principal, annualRate: annualRate, termMonths: termMonths, scheme: scheme, firstPayment: firstPayment).first?.payment
    }
}

// MARK: - Calendar

/// A day in the life of a loan.
struct LoanEvent: Identifiable {
    enum Kind {
        case started
        /// A payment of the schedule; `isNext` is the one to record now.
        case payment(LoanInstallment, isNext: Bool)
        case extra(LoanExtraPayment)
    }

    let loan: Loan
    let date: Date
    let kind: Kind

    var amount: Minor {
        switch kind {
        case .started: loan.principal
        case .payment(let row, _): row.payment
        case .extra(let extra): extra.amount
        }
    }

    var id: String {
        switch kind {
        case .started: "\(loan.id).started"
        case .payment(let row, _): "\(loan.id).\(row.index)"
        case .extra(let extra): "\(extra.id)"
        }
    }
}

extension Book {
    /// Loans whose name, lender or note has `text` in it; all of them for an empty text.
    func loans(matching text: String) -> [Loan] {
        let needle = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard !needle.isEmpty else { return allLoans }
        return allLoans.filter { "\($0.name) \($0.lender) \($0.note)".lowercased().contains(needle) }
    }

    /// What happens with `loans` in `range`, by date.
    func events(of loans: [(loan: Loan, summary: LoanSummary)], in range: DateRange) -> [LoanEvent] {
        loans.flatMap { loan, summary in
            let next = summary.nextInstallment?.index
            return [LoanEvent(loan: loan, date: loan.start, kind: .started)]
                + summary.schedule.map { LoanEvent(loan: loan, date: $0.date, kind: .payment($0, isNext: $0.index == next)) }
                + loan.extras.map { LoanEvent(loan: loan, date: $0.date, kind: .extra($0)) }
        }
        .filter { range.contains($0.date) }
        .sorted { ($0.date, $0.loan.name) < ($1.date, $1.loan.name) }
    }

    /// What `events` take out of the accounts, in the base currency.
    func spending(on events: [LoanEvent]) -> Minor {
        events.reduce(Minor(0)) { sum, event in
            if case .started = event.kind { return sum }
            return sum + toBase(event.amount, currency(of: event.loan.accountID))
        }
    }
}
