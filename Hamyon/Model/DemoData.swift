#if DEBUG
import Foundation

/// Three months of made-up records for checking the screens. Debug builds only, with the `-HamyonDemo` launch argument.
enum DemoData {
    static var requested: Bool { ProcessInfo.processInfo.arguments.contains("-HamyonDemo") }

    /// `-HamyonBig`: about ten years of the same records, to feel how the screens behave with a lot of data.
    static func bigBook() -> Book {
        var book = book()
        let base = book.records
        for years in 1...40 {
            book.records += base.map { var r = $0; r.id = UUID(); r.date = r.date.addingTimeInterval(Double(-years) * 90 * 86400); return r }
        }
        return book
    }

    static func book(now: Date = .now) -> Book {
        var book = DefaultData.book(base: "TJS")
        book.currencies.append(Currency(code: "USD", rate: Decimal(string: "10.95") ?? 11))
        let cash = book.accounts[0].id
        let card = Account(name: "Карта Алиф", kind: .card, currency: "TJS", initialBalance: 4200_00, color: 2, order: 1)
        let dollars = Account(name: "Доллары", kind: .savings, currency: "USD", initialBalance: 600_00, color: 4, order: 2)
        book.accounts += [card, dollars]
        // `-HamyonManyAccounts`: seven accounts, to see how Home holds them.
        if ProcessInfo.processInfo.arguments.contains("-HamyonManyAccounts") {
            book.accounts += [Account(name: "Сбережения", kind: .savings, currency: "TJS", initialBalance: 21_420_00, color: 7, order: 3),
                              Account(name: "Инвестиции", kind: .savings, currency: "USD", initialBalance: 2000_00, color: 8, order: 4),
                              Account(name: "Корти милли", kind: .card, currency: "TJS", initialBalance: 14_801_16, color: 3, order: 5),
                              Account(name: "Кредитная карта", kind: .card, currency: "TJS", initialBalance: -1_250_00, color: 5, order: 6)]
        }
        book.accounts[0].initialBalance = 850_00

        func category(_ name: String) -> UUID? { book.categories.first { $0.name == name }?.id }
        let calendar = AppCalendar.current
        func day(_ back: Int, _ hour: Int = 13) -> Date {
            let date = calendar.date(byAdding: .day, value: -back, to: now.startOfDay) ?? now
            return calendar.date(byAdding: .hour, value: hour, to: date) ?? date
        }

        let trip = RecordLabel(name: "Поездка в Худжанд", color: 6)
        book.labels = [trip, RecordLabel(name: "Работа", color: 2)]

        var records: [Record] = []
        for back in stride(from: 0, to: 90, by: 1) {
            if back % 2 == 0 {
                records.append(Record(type: .expense, amount: Minor(45_00 + (back * 7 % 60) * 100), accountID: back % 4 == 0 ? cash : card.id,
                                      categoryID: category(back % 6 == 0 ? "Рынок" : "Магазин у дома"), date: day(back, 18)))
            }
            if back % 3 == 0 {
                records.append(Record(type: .expense, amount: 18_00, accountID: card.id, categoryID: category("Кофе"), date: day(back, 9), payee: "Кофейня"))
            }
            if back % 5 == 1 {
                records.append(Record(type: .expense, amount: Minor(25_00 + back * 10), accountID: cash, categoryID: category("Такси"), date: day(back, 20)))
            }
            if back % 11 == 4 {
                records.append(Record(type: .expense, amount: 320_00, accountID: card.id, categoryID: category("Одежда и обувь"), date: day(back, 16)))
            }
            if back % 30 == 2 {
                records.append(Record(type: .income, amount: 7500_00, accountID: card.id, categoryID: category("Зарплата"), date: day(back, 10), payee: "ООО Сомон"))
                records.append(Record(type: .expense, amount: 2500_00, accountID: card.id, categoryID: category("Аренда"), date: day(back - 1, 11)))
                records.append(Record(type: .transfer, amount: 1000_00, accountID: card.id, toAccountID: cash, date: day(back - 1, 12), note: "Снятие в банкомате"))
            }
            if back % 15 == 7 {
                records.append(Record(type: .expense, amount: 210_00, accountID: card.id, categoryID: category("Коммунальные услуги"), date: day(back, 15)))
            }
        }
        records.append(Record(type: .expense, amount: 480_00, accountID: cash, categoryID: category("Путешествия"), date: day(12), labelIDs: [trip.id]))
        records.append(Record(type: .income, amount: 1200_00, accountID: card.id, categoryID: category("Подработка"), date: day(20), note: "Перевод текста"))
        book.records = records

        book.budgets = [
            Budget(name: "Еда", amount: 2500_00, categoryIDs: [category("Продукты"), category("Кафе и рестораны")].compactMap { $0 }, color: 0),
            Budget(name: "Транспорт", amount: 600_00, categoryIDs: [category("Транспорт")].compactMap { $0 }, color: 2),
        ]
        book.planned = [
            PlannedPayment(name: "Аренда квартиры", amount: 2500_00, accountID: card.id, categoryID: category("Аренда"),
                           startDate: calendar.date(byAdding: .day, value: 5, to: now) ?? now),
            PlannedPayment(name: "Мобильная связь", amount: 75_00, accountID: card.id, categoryID: category("Мобильная связь"),
                           startDate: day(1)),
        ]
        book.goals = [
            Goal(name: "Отпуск на Искандеркуль", target: 6000_00, saved: 2300_00,
                 desiredDate: calendar.date(byAdding: .month, value: 7, to: now), icon: "sun.max.fill", color: 6),
            Goal(name: "Новый ноутбук", target: 9000_00, saved: 1200_00, icon: "desktopcomputer", color: 3),
        ]
        let debt = Debt(direction: .lent, person: "Фаррух", accountID: cash, amount: 500_00, date: day(25), dueDate: day(-10))
        book.debts = [debt]
        book.records.append(Record(type: .expense, amount: 500_00, accountID: cash, categoryID: category("Долги и займы"),
                                   date: day(25), note: "Дал в долг: Фаррух", payee: "Фаррух", debtID: debt.id))
        book.records.append(Record(type: .income, amount: 200_00, accountID: cash,
                                   categoryID: book.categories.first { $0.name == "Долги и займы" && $0.kind == .income }?.id,
                                   date: day(8), note: "Возврат долга: Фаррух", payee: "Фаррух", debtID: debt.id))
        let loanStart = calendar.date(byAdding: .month, value: -3, to: now) ?? now
        book.loans = [Loan(name: "Автокредит", lender: "Банк Эсхата", principal: 30_000_00, annualRate: 18, termMonths: 24, scheme: .annuity,
                           start: loanStart, firstPayment: calendar.date(byAdding: .month, value: 1, to: loanStart) ?? now,
                           accountID: card.id, handled: 2, color: 2)]
        book.templates = [RecordTemplate(name: "Кофе", amount: 18_00, accountID: card.id, categoryID: category("Кофе"), payee: "Кофейня")]
        return book
    }
}
#endif
