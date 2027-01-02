import Foundation

/// Three months of made-up records: offered to a new user after the guide, and used to check the screens
/// (the `-HamyonDemo` launch argument, debug builds only).
enum DemoData {
    static var requested: Bool { LaunchArguments.contains("-HamyonDemo") }

    /// `-HamyonBig`: about ten years of the same records, to feel how the screens behave with a lot of data.
    static func bigBook() -> Book {
        var book = book()
        let base = book.records
        for years in 1...40 {
            book.records += base.map { var r = $0; r.id = UUID(); r.date = r.date.addingTimeInterval(Double(-years) * 90 * 86400); return r }
        }
        return book
    }

    /// Roughly what one unit of a currency is worth in somoni. Only for made-up amounts and the made-up rate.
    private static let worth: [String: Double] = [
        "TJS": 1, "USD": 10.95, "EUR": 12, "RUB": 0.13, "UZS": 0.0009, "KZT": 0.021, "KGS": 0.125, "CNY": 1.5, "TRY": 0.27,
        "AED": 3, "GBP": 14, "JPY": 0.072, "CHF": 13, "UAH": 0.26, "BYN": 3.5, "AZN": 6.4, "GEL": 4, "AMD": 0.028, "INR": 0.125, "KRW": 0.0078,
    ]

    /// The amounts are written in somoni and restated in the main currency, rounded to three digits so they look like prices.
    private static func restated(_ amount: Minor, in base: String) -> Minor {
        guard let worth = worth[base], worth != 1, amount != 0 else { return amount }
        let value = Double(amount) / worth
        let step = pow(10, floor(log10(abs(value))) - 2)
        return Minor((value / step).rounded() * step)
    }

    static func book(base: String = "TJS", now: Date = .now) -> Book {
        var book = DefaultData.book(base: base)
        // The savings are in another currency than everything else.
        let foreign = base == "USD" ? "EUR" : "USD"
        let rate = (worth[foreign] ?? 1) / (worth[base] ?? 1)
        book.currencies.append(Currency(code: foreign, rate: Decimal(string: String(format: "%.4g", locale: Locale(identifier: "en_US_POSIX"), rate)) ?? 1))
        func sum(_ amount: Minor) -> Minor { restated(amount, in: base) }
        let cash = book.accounts[0].id
        let card = Account(name: tr("Карта"), kind: .card, currency: base, initialBalance: sum(4200_00), color: 2, order: 1)
        let dollars = Account(name: tr("Сбережения"), kind: .savings, currency: foreign, initialBalance: 600_00, color: 4, order: 2)
        book.accounts += [card, dollars]
        // `-HamyonManyAccounts`: seven accounts, to see how Home holds them.
        if LaunchArguments.contains("-HamyonManyAccounts") {
            book.accounts += [Account(name: "Сбережения", kind: .savings, currency: base, initialBalance: sum(21_420_00), color: 7, order: 3),
                              Account(name: "Инвестиции", kind: .savings, currency: foreign, initialBalance: 2000_00, color: 8, order: 4),
                              Account(name: "Вторая карта", kind: .card, currency: base, initialBalance: sum(14_801_16), color: 3, order: 5),
                              Account(name: "Кредитная карта", kind: .card, currency: base, initialBalance: sum(-1_250_00), color: 5, order: 6)]
        }
        book.accounts[0].initialBalance = sum(850_00)

        func category(_ name: String) -> UUID? { book.categories.first { spellings(name).contains($0.name) }?.id }
        let calendar = AppCalendar.current
        func day(_ back: Int, _ hour: Int = 13) -> Date {
            let date = calendar.date(byAdding: .day, value: -back, to: now.startOfDay) ?? now
            return calendar.date(byAdding: .hour, value: hour, to: date) ?? date
        }

        let trip = RecordLabel(name: tr("Поездка в Худжанд"), color: 6)
        book.labels = [trip, RecordLabel(name: tr("Работа"), color: 2)]

        var records: [Record] = []
        for back in stride(from: 0, to: 90, by: 1) {
            if back % 2 == 0 {
                records.append(Record(type: .expense, amount: sum(Minor(45_00 + (back * 7 % 60) * 100)), accountID: back % 4 == 0 ? cash : card.id,
                                      categoryID: category(back % 6 == 0 ? "Рынок" : "Магазин у дома"), date: day(back, 18)))
            }
            if back % 3 == 0 {
                records.append(Record(type: .expense, amount: sum(18_00), accountID: card.id, categoryID: category("Кофе"), date: day(back, 9), payee: tr("Кофейня")))
            }
            if back % 5 == 1 {
                records.append(Record(type: .expense, amount: sum(Minor(25_00 + back * 10)), accountID: cash, categoryID: category("Такси"), date: day(back, 20)))
            }
            if back % 11 == 4 {
                records.append(Record(type: .expense, amount: sum(320_00), accountID: card.id, categoryID: category("Одежда и обувь"), date: day(back, 16)))
            }
            if back % 30 == 2 {
                records.append(Record(type: .income, amount: sum(7500_00), accountID: card.id, categoryID: category("Зарплата"), date: day(back, 10), payee: tr("ООО Сомон")))
                records.append(Record(type: .expense, amount: sum(2500_00), accountID: card.id, categoryID: category("Аренда"), date: day(back - 1, 11)))
                records.append(Record(type: .transfer, amount: sum(1000_00), accountID: card.id, toAccountID: cash, date: day(back - 1, 12), note: tr("Снятие в банкомате")))
            }
            if back % 15 == 7 {
                records.append(Record(type: .expense, amount: sum(210_00), accountID: card.id, categoryID: category("Коммунальные услуги"), date: day(back, 15)))
            }
        }
        records.append(Record(type: .expense, amount: sum(480_00), accountID: cash, categoryID: category("Путешествия"), date: day(12), labelIDs: [trip.id]))
        records.append(Record(type: .income, amount: sum(1200_00), accountID: card.id, categoryID: category("Подработка"), date: day(20), note: tr("Перевод текста")))
        book.records = records

        book.budgets = [
            Budget(name: tr("Еда"), amount: sum(2500_00), categoryIDs: [category("Продукты"), category("Кафе и рестораны")].compactMap { $0 }, color: 0),
            Budget(name: tr("Транспорт"), amount: sum(600_00), categoryIDs: [category("Транспорт")].compactMap { $0 }, color: 2),
        ]
        book.planned = [
            PlannedPayment(name: tr("Аренда квартиры"), amount: sum(2500_00), accountID: card.id, categoryID: category("Аренда"),
                           startDate: calendar.date(byAdding: .day, value: 5, to: now) ?? now),
            PlannedPayment(name: tr("Мобильная связь"), amount: sum(75_00), accountID: card.id, categoryID: category("Мобильная связь"),
                           startDate: day(1)),
        ]
        book.goals = [
            Goal(name: tr("Отпуск на Искандеркуль"), target: sum(6000_00), saved: sum(2300_00),
                 desiredDate: calendar.date(byAdding: .month, value: 7, to: now), icon: "sun.max.fill", color: 6),
            Goal(name: tr("Новый ноутбук"), target: sum(9000_00), saved: sum(1200_00), icon: "desktopcomputer", color: 3),
        ]
        let friend = tr("Фаррух")
        let debt = Debt(direction: .lent, person: friend, accountID: cash, amount: sum(500_00), date: day(25), dueDate: day(-10))
        book.debts = [debt]
        book.records.append(Record(type: .expense, amount: sum(500_00), accountID: cash, categoryID: category("Долги и займы"),
                                   date: day(25), note: tr("Дал в долг: \(friend)"), payee: friend, debtID: debt.id))
        book.records.append(Record(type: .income, amount: sum(200_00), accountID: cash,
                                   categoryID: book.categories.first { spellings("Долги и займы").contains($0.name) && $0.kind == .income }?.id,
                                   date: day(8), note: tr("Возврат долга: \(friend)"), payee: friend, debtID: debt.id))
        let loanStart = calendar.date(byAdding: .month, value: -3, to: now) ?? now
        book.loans = [Loan(name: tr("Автокредит"), lender: tr("Банк"), principal: sum(30_000_00), annualRate: 18, termMonths: 24, scheme: .annuity,
                           start: loanStart, firstPayment: calendar.date(byAdding: .month, value: 1, to: loanStart) ?? now,
                           accountID: card.id, handled: 2, color: 2)]
        book.templates = [RecordTemplate(name: tr("Кофе"), amount: sum(18_00), accountID: card.id, categoryID: category("Кофе"), payee: tr("Кофейня"))]
        return book
    }
}
