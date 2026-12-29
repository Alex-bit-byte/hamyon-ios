import Foundation
import WidgetKit

/// Builds what the widgets show from the book and hands it over through the shared app group folder.
enum WidgetFeed {
    private static var last: WidgetSnapshot?

    /// Called when the app leaves the screen (and a moment after it starts), never while the user works:
    /// the numbers cost a pass over all records, and the widgets cannot be seen from inside the app anyway.
    static func publish(_ book: Book) {
        var snapshot = make(book)
        // Nothing changed except the time: leave the widgets alone.
        snapshot.updated = last?.updated ?? snapshot.updated
        guard snapshot != last else { return }
        snapshot.updated = .now
        last = snapshot
        snapshot.save()
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func make(_ book: Book, now: Date = .now) -> WidgetSnapshot {
        var snapshot = WidgetSnapshot()
        guard book.isSetUp else { return snapshot }
        let calendar = AppCalendar.current
        let currency = book.baseCurrency
        // The same rule as the app: hidden amounts and a locked app show dots.
        let masked = Privacy.shared.hidden || AppSettings.shared.requireUnlock
        func money(_ value: Minor) -> String { Money.format(value, currency, masked: masked) }

        snapshot.isSetUp = true
        snapshot.language = Language.shared.current.rawValue
        snapshot.currency = CurrencyCatalog.symbol(currency)
        snapshot.day = now.startOfDay
        snapshot.zero = money(0)
        snapshot.balance = money(book.totalBalance())

        let today = now.startOfDay
        if !masked {
            let ends = (0..<14).reversed().compactMap { back -> Date? in
                guard let day = calendar.date(byAdding: .day, value: -back, to: today),
                      let end = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
                return end
            }
            snapshot.trend = book.totalBalances(before: ends).map { Money.double($0) }
        }

        let month = Period(mode: .month, anchor: now).range
        if let forecast = book.forecast(to: month, now: now) {
            snapshot.forecast = money(forecast.end)
            snapshot.forecastNote = tr("к концу месяца")
        } else {
            snapshot.forecast = snapshot.balance
            snapshot.forecastNote = tr("сейчас")
        }
        let todayRange = DateRange(start: today, end: calendar.date(byAdding: .day, value: 1, to: today) ?? today)
        snapshot.spentToday = money(book.total(.expense, in: todayRange))
        snapshot.spentMonth = money(book.total(.expense, in: month))
        snapshot.incomeMonth = money(book.total(.income, in: month))

        snapshot.payments = book.planned
            .compactMap { payment -> (Date, PlannedPayment)? in book.nextDate(of: payment).map { ($0, payment) } }
            .sorted { $0.0 < $1.0 }
            .prefix(4)
            .map { date, payment in
                WidgetSnapshot.Payment(
                    name: payment.name, when: date.startOfDay < today ? tr("просрочен") : date.dayTitle.lowercased(),
                    amount: money(book.toBase(payment.amount, book.currency(of: payment.accountID))),
                    overdue: date.startOfDay < today, income: payment.type == .income,
                    day: date.startOfDay, dayName: date.dayName.lowercased())
            }

        snapshot.budgets = book.budgets.prefix(4).map { budget in
            let status = book.status(of: budget, at: now)
            let share = status.limit > 0 ? Double(status.spent) / Double(status.limit) : 0
            let left = status.remaining
            return WidgetSnapshot.Budget(
                name: budget.name, share: share,
                left: left >= 0 ? tr("осталось \(money(left))") : tr("превышено на \(money(-left))"),
                color: budget.color, over: left < 0)
        }
        return snapshot
    }
}
