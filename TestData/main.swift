// Builds a year of made-up data and saves it as a Hamyon backup file for manual testing.
// Run: sh TestData/generate.sh
// The dates are counted back from today, so run it again when the file gets old.

import Foundation

let now = Date.now
let calendar = AppCalendar.current
let today = now.startOfDay

/// The same "random" numbers on every run.
struct Dice {
    var state: UInt64 = 20261113
    mutating func next(_ bound: Int) -> Int {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Int((state >> 33) % UInt64(max(1, bound)))
    }
    mutating func chance(_ percent: Int) -> Bool { next(100) < percent }
    mutating func pick<T>(_ items: [T]) -> T { items[next(items.count)] }
}
var dice = Dice()

func daysAgo(_ back: Int, hour: Int = 13, minute: Int = 0) -> Date {
    let day = calendar.date(byAdding: .day, value: -back, to: today) ?? today
    return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
}

var book = DefaultData.book(base: "TJS")
book.currencies += [Currency(code: "USD", rate: Decimal(string: "10.95")!), Currency(code: "RUB", rate: Decimal(string: "0.12")!)]

// MARK: Accounts

book.accounts[0].initialBalance = 1_500_00
let cash = book.accounts[0].id
let card = Account(name: "Карта Алиф", kind: .card, currency: "TJS", initialBalance: 4_000_00, color: 2, order: 1)
let savings = Account(name: "Сбережения", kind: .savings, currency: "TJS", initialBalance: 10_000_00, color: 5, order: 2)
let dollars = Account(name: "Доллары", kind: .cash, currency: "USD", initialBalance: 600_00, color: 4, order: 3)
let rubles = Account(name: "Карта в рублях", kind: .card, currency: "RUB", initialBalance: 25_000_00, color: 7, order: 4)
let invest = Account(name: "Инвестиции", kind: .investment, currency: "USD", initialBalance: 2_000_00, color: 8, excludedFromStats: true, order: 5)
let old = Account(name: "Старая карта", kind: .card, currency: "TJS", initialBalance: 0, color: 9, archived: true, order: 6)
book.accounts += [card, savings, dollars, rubles, invest, old]

func category(_ name: String, _ kind: CategoryKind = .expense) -> UUID? {
    book.categories.first { $0.name == name && $0.kind == kind }?.id
}

// MARK: Labels and templates

let trip = RecordLabel(name: "Отпуск", color: 6)
let work = RecordLabel(name: "Работа", color: 2)
let kids = RecordLabel(name: "Дети", color: 4)
book.labels = [trip, work, kids, RecordLabel(name: "Старая метка", color: 1, archived: true)]

book.templates = [
    RecordTemplate(name: "Кофе по дороге", amount: 18_00, accountID: card.id, categoryID: category("Кофе"), payee: "Кофейня"),
    RecordTemplate(name: "Такси домой", amount: 25_00, accountID: cash, categoryID: category("Такси")),
    RecordTemplate(name: "Снять наличные", type: .transfer, amount: 500_00, accountID: card.id, toAccountID: cash),
    RecordTemplate(name: "Подработка", type: .income, amount: 800_00, accountID: card.id, categoryID: category("Подработка", .income), labelIDs: [work.id]),
]

// MARK: A year of records

/// The dollar a year ago was cheaper: records remember the rate of their month.
func dollarRate(_ back: Int) -> Decimal { Decimal(string: "10.95")! - Decimal(back / 30) * Decimal(string: "0.03")! }

var records: [Record] = []
let shops = ["Ашан", "Пайкар", "Магазин у дома", "Ёвар"]
for back in stride(from: 365, through: 0, by: -1) {
    let date = daysAgo(back)
    let parts = calendar.dateComponents([.day, .month, .weekday], from: date)
    let day = parts.day ?? 1, month = parts.month ?? 1, weekday = parts.weekday ?? 1

    // Food most days, from the card or in cash.
    if dice.chance(80) {
        let market = dice.chance(25)
        records.append(Record(type: .expense, amount: Minor(35_00 + dice.next(140) * 100 + dice.next(10) * 10),
                              accountID: market ? cash : card.id, categoryID: category(market ? "Рынок" : "Магазин у дома"),
                              date: daysAgo(back, hour: 17 + dice.next(4), minute: dice.next(60)),
                              payee: market ? "" : dice.pick(shops), paymentType: market ? .cash : .debitCard))
    }
    if weekday != 1, dice.chance(55) {
        records.append(Record(type: .expense, amount: Minor(15_00 + dice.next(12) * 100), accountID: card.id, categoryID: category("Кофе"),
                              date: daysAgo(back, hour: 8 + dice.next(3), minute: dice.next(60)), payee: "Кофейня", paymentType: .debitCard))
    }
    if dice.chance(35) {
        records.append(Record(type: .expense, amount: Minor(15_00 + dice.next(30) * 100), accountID: cash, categoryID: category("Такси"),
                              date: daysAgo(back, hour: 19 + dice.next(4), minute: dice.next(60))))
    }
    if dice.chance(30) {
        records.append(Record(type: .expense, amount: Minor(3_00 + dice.next(4) * 100), accountID: cash, categoryID: category("Общественный транспорт"),
                              date: daysAgo(back, hour: 8, minute: dice.next(50))))
    }
    if weekday == 7, dice.chance(60) {
        records.append(Record(type: .expense, amount: Minor(120_00 + dice.next(260) * 100), accountID: card.id, categoryID: category("Кафе и рестораны"),
                              date: daysAgo(back, hour: 20, minute: dice.next(60)), note: "Ужин", paymentType: .debitCard))
    }
    if dice.chance(8) {
        records.append(Record(type: .expense, amount: Minor(60_00 + dice.next(90) * 100), accountID: card.id, categoryID: category("Доставка еды"),
                              date: daysAgo(back, hour: 21, minute: dice.next(60)), paymentType: .web))
    }
    if dice.chance(6) {
        records.append(Record(type: .expense, amount: Minor(150_00 + dice.next(600) * 100), accountID: card.id, categoryID: category("Одежда и обувь"),
                              date: daysAgo(back, hour: 15, minute: dice.next(60)), paymentType: .debitCard))
    }
    if dice.chance(7) {
        records.append(Record(type: .expense, amount: Minor(25_00 + dice.next(180) * 100), accountID: cash, categoryID: category("Аптека"),
                              date: daysAgo(back, hour: 12, minute: dice.next(60))))
    }
    if dice.chance(5) {
        records.append(Record(type: .expense, amount: Minor(40_00 + dice.next(200) * 100), accountID: card.id, categoryID: category("Образование"),
                              date: daysAgo(back, hour: 16, minute: dice.next(60)), note: "Кружок и тетради", labelIDs: [kids.id]))
    }
    if dice.chance(4) {
        records.append(Record(type: .expense, amount: Minor(80_00 + dice.next(300) * 100), accountID: card.id, categoryID: category("Для дома"),
                              date: daysAgo(back, hour: 14, minute: dice.next(60))))
    }
    if dice.chance(3) {
        records.append(Record(type: .expense, amount: Minor(50_00 + dice.next(150) * 100), accountID: card.id, categoryID: category("Кино и события"),
                              date: daysAgo(back, hour: 19, minute: dice.next(60))))
    }
    if weekday == 3, dice.chance(50) {
        records.append(Record(type: .expense, amount: Minor(180_00 + dice.next(120) * 100), accountID: card.id, categoryID: category("Топливо"),
                              date: daysAgo(back, hour: 9, minute: dice.next(60)), payee: "АЗС", paymentType: .debitCard))
    }

    // Monthly things.
    if day == 10 {
        records.append(Record(type: .income, amount: 6_500_00, accountID: card.id, categoryID: category("Зарплата", .income),
                              date: daysAgo(back, hour: 10), note: "Аванс", payee: "ООО Сомон", labelIDs: [work.id], paymentType: .bankTransfer))
    }
    if day == 25 {
        records.append(Record(type: .income, amount: 7_000_00, accountID: card.id, categoryID: category("Зарплата", .income),
                              date: daysAgo(back, hour: 10), payee: "ООО Сомон", labelIDs: [work.id], paymentType: .bankTransfer))
    }
    if day == 5 {
        records.append(Record(type: .expense, amount: Minor(210_00 + dice.next(120) * 100), accountID: card.id, categoryID: category("Коммунальные услуги"),
                              date: daysAgo(back, hour: 11), paymentType: .web))
        records.append(Record(type: .transfer, amount: 1_500_00, accountID: card.id, toAccountID: cash, date: daysAgo(back, hour: 12), note: "Снял наличные"))
    }
    if day == 26 {
        records.append(Record(type: .transfer, amount: 800_00, accountID: card.id, toAccountID: savings.id, date: daysAgo(back, hour: 12), note: "В копилку"))
    }
    if day == 15, dice.chance(60) {
        records.append(Record(type: .income, amount: Minor(400_00 + dice.next(900) * 100), accountID: card.id, categoryID: category("Подработка", .income),
                              date: daysAgo(back, hour: 18), note: "Заказ", labelIDs: [work.id]))
    }
    if day == 1, month % 3 == 0 {
        records.append(Record(type: .income, amount: Minor(40_00 + dice.next(60) * 100), accountID: savings.id, categoryID: category("Проценты и кешбэк", .income),
                              date: daysAgo(back, hour: 9), note: "Проценты по вкладу"))
    }

    // Dollars: bought every other month, spent now and then; each record keeps the rate of its month.
    if day == 12, month % 2 == 0 {
        let rate = dollarRate(back)
        let bought: Minor = 100_00
        records.append(Record(type: .transfer, amount: Money.minor(Money.decimal(bought) * rate), accountID: card.id, toAccountID: dollars.id,
                              toAmount: bought, date: daysAgo(back, hour: 13), note: "Купил доллары"))
    }
    if dice.chance(2) {
        records.append(Record(type: .expense, amount: Minor(10_00 + dice.next(40) * 100), accountID: dollars.id, categoryID: category("Электроника"),
                              date: daysAgo(back, hour: 15), note: "Заказ из-за границы", paymentType: .web, rate: dollarRate(back)))
    }
    // Roubles: a subscription from the rouble card every month.
    if day == 18 {
        records.append(Record(type: .expense, amount: 399_00, accountID: rubles.id, categoryID: category("Подписки"),
                              date: daysAgo(back, hour: 7), payee: "Онлайн-кинотеатр", paymentType: .web, rate: Decimal(string: "0.12")!))
    }
}

// Paid abroad in dollars from the somoni card: the record keeps what was paid and what the bank took.
records.append(Record(type: .expense, amount: 548_00, accountID: card.id, categoryID: category("Электроника"), date: daysAgo(40, hour: 16),
                      note: "Наушники", payee: "Интернет-магазин", paymentType: .web, originalAmount: 50_00, originalCurrency: "USD"))

// A summer trip, labelled.
for offset in 0..<8 {
    let back = 120 - offset
    records.append(Record(type: .expense, amount: Minor(250_00 + dice.next(500) * 100), accountID: offset % 2 == 0 ? card.id : cash,
                          categoryID: category("Путешествия"), date: daysAgo(back, hour: 14), note: "Искандеркуль", labelIDs: [trip.id]))
}
records.append(Record(type: .expense, amount: 1_200_00, accountID: card.id, categoryID: category("Подарки"), date: daysAgo(310, hour: 15), note: "Новый год", labelIDs: [kids.id]))
records.append(Record(type: .income, amount: 500_00, accountID: cash, categoryID: category("Подарки и помощь", .income), date: daysAgo(200, hour: 12), note: "На день рождения"))
records.append(Record(type: .income, amount: 320_00, accountID: card.id, categoryID: category("Возвраты", .income), date: daysAgo(33, hour: 12), note: "Вернул куртку"))
records.append(Record(type: .expense, amount: 95_00, accountID: card.id, categoryID: category("Комиссии"), date: daysAgo(60, hour: 9), note: "Обслуживание карты", status: .reconciled))
records.append(Record(type: .expense, amount: 640_00, accountID: card.id, categoryID: category("Обслуживание"), date: daysAgo(75, hour: 11), note: "Замена масла", status: .pending))
// A record dated tomorrow, to see how future records behave.
records.append(Record(type: .expense, amount: 300_00, accountID: card.id, categoryID: category("Врачи"), date: daysAgo(-1, hour: 10), note: "Запись к врачу"))
book.records = records

// MARK: Budgets

book.budgets = [
    Budget(name: "Еда", amount: 3_500_00, categoryIDs: [category("Продукты"), category("Кафе и рестораны")].compactMap { $0 }, color: 0),
    Budget(name: "Транспорт", amount: 900_00, categoryIDs: [category("Транспорт"), category("Автомобиль")].compactMap { $0 }, color: 3),
    Budget(name: "Кофе на неделю", amount: 90_00, period: .week, categoryIDs: [category("Кофе")].compactMap { $0 }, alertPercent: 70, color: 1),
    Budget(name: "Одежда на год", amount: 7_000_00, period: .year, categoryIDs: [category("Одежда и обувь")].compactMap { $0 }, color: 5),
    Budget(name: "Отпуск", amount: 5_000_00, period: .once, start: daysAgo(125), end: daysAgo(110), labelIDs: [trip.id], color: 6),
    Budget(name: "Наличные", amount: 2_000_00, accountIDs: [cash], color: 9),
]

// MARK: Goals

book.goals = [
    Goal(name: "Отпуск на море", target: 12_000_00, saved: 4_600_00, desiredDate: daysAgo(-240), icon: "airplane", color: 6),
    Goal(name: "Новый ноутбук", target: 9_000_00, saved: 9_000_00, icon: "desktopcomputer", color: 3, note: "Накоплено полностью, можно снять"),
    Goal(name: "Подушка безопасности", target: 30_000_00, saved: 11_000_00, icon: "banknote.fill", color: 0, state: .paused),
    Goal(name: "Велосипед", target: 2_500_00, saved: 0, icon: "bicycle", color: 2, state: .reached),
    Goal(name: "Ремонт кухни", target: 20_000_00, saved: 1_500_00, desiredDate: daysAgo(-30), icon: "hammer.fill", color: 4, note: "Срок близко"),
]

// The store stamps the change times, fills the rates and keeps the deposits of goals in step.
let store = Store(fileURL: nil, book: Book())
store.update { $0 = book }
for goal in book.goals { store.save(goal) }

// MARK: Planned payments: a year back, recorded up to today

func plan(_ payment: PlannedPayment, leaveDue: Int = 0, skipEvery: Int = 0) {
    store.save(payment)
    var done = 0
    while let next = store.book.nextDate(of: store.book.planned.first { $0.id == payment.id }!), next <= now {
        if leaveDue > 0, store.book.occurrences(of: store.book.planned.first { $0.id == payment.id }!, in: DateRange(start: .distantPast, end: now)).count <= leaveDue { break }
        if skipEvery > 0, done % skipEvery == skipEvery - 1 { store.skip(planned: payment.id) } else { store.confirm(planned: payment.id) }
        done += 1
    }
}

plan(PlannedPayment(name: "Аренда квартиры", amount: 2_500_00, accountID: card.id, categoryID: category("Аренда"),
                    startDate: daysAgo(363, hour: 9), payee: "Хозяин квартиры", paymentType: .bankTransfer,
                    remind: true, remindDayBefore: true, remindOnDay: true, remindMinutes: 9 * 60), leaveDue: 1)
plan(PlannedPayment(name: "Интернет", amount: 150_00, accountID: card.id, categoryID: category("Связь и интернет"),
                    startDate: daysAgo(358, hour: 8), autoConfirm: true, paymentType: .web))
plan(PlannedPayment(name: "Мобильная связь", amount: 60_00, accountID: card.id, categoryID: category("Мобильная связь"),
                    startDate: daysAgo(350, hour: 8), remind: true, remindDayBefore: false, remindOnDay: true, remindMinutes: 18 * 60 + 30))
plan(PlannedPayment(name: "Спортзал", amount: 300_00, accountID: card.id, categoryID: category("Спорт"),
                    startDate: daysAgo(340, hour: 7)), skipEvery: 4)
plan(PlannedPayment(name: "Кружок по рисованию", amount: 80_00, accountID: cash, categoryID: category("Образование"),
                    startDate: daysAgo(120, hour: 16), repeatUnit: .week, labelIDs: [kids.id]), leaveDue: 2)
plan(PlannedPayment(name: "Страховка машины", amount: 1_400_00, accountID: card.id, categoryID: category("Обслуживание"),
                    startDate: daysAgo(350, hour: 10), repeatUnit: .year, remind: true))
plan(PlannedPayment(name: "В копилку", type: .transfer, amount: 500_00, accountID: card.id, toAccountID: savings.id,
                    startDate: daysAgo(170, hour: 12), repeatEvery: 2))
plan(PlannedPayment(name: "Откладываю доллары", type: .transfer, amount: 550_00, accountID: card.id, toAccountID: dollars.id,
                    startDate: daysAgo(80, hour: 12)))
plan(PlannedPayment(name: "Пенсия родителям", type: .income, amount: 900_00, accountID: cash, categoryID: category("Подарки и помощь", .income),
                    startDate: daysAgo(200, hour: 11), endDate: daysAgo(20)))
store.save(PlannedPayment(name: "Налог на имущество", amount: 450_00, accountID: card.id, categoryID: category("Налоги"),
                          startDate: daysAgo(-12, hour: 10), repeatUnit: .none, remind: true))
store.save(PlannedPayment(name: "Подарок на свадьбу", amount: 1_000_00, accountID: cash, categoryID: category("Подарки"),
                          startDate: daysAgo(9, hour: 10), repeatUnit: .none))

// MARK: Debts

let lent = Debt(direction: .lent, person: "Фаррух", accountID: cash, amount: 1_000_00, date: daysAgo(90, hour: 14), dueDate: daysAgo(-20))
store.save(lent)
store.addRepayment(to: lent.id, amount: 400_00, accountID: cash, date: daysAgo(45, hour: 14))
let closed = Debt(direction: .borrowed, person: "Зарина", note: "До зарплаты", accountID: card.id, amount: 700_00, date: daysAgo(160, hour: 12))
store.save(closed)
store.addRepayment(to: closed.id, amount: 700_00, accountID: card.id, date: daysAgo(140, hour: 12))
store.save(Debt(direction: .lent, person: "Бахтиёр", accountID: dollars.id, amount: 100_00, date: daysAgo(70, hour: 15), dueDate: daysAgo(10)))
let forgiven = Debt(direction: .lent, person: "Сосед", accountID: cash, amount: 50_00, date: daysAgo(250, hour: 18))
store.save(forgiven)
store.setState(.forgiven, debt: forgiven.id)
store.save(Debt(direction: .borrowed, person: "Брат", accountID: cash, amount: 2_000_00, date: daysAgo(15, hour: 13), dueDate: daysAgo(-45)))

// MARK: Loans

let car = Loan(name: "Автокредит", lender: "Банк Эсхата", principal: 60_000_00, annualRate: 18, termMonths: 36,
               start: daysAgo(300, hour: 10), firstPayment: daysAgo(270, hour: 10), accountID: card.id, remind: true, autoPay: true, color: 3)
// The loan money arrives on the card and goes to the seller the same day.
store.save(car, creditToAccount: true)
store.save(Record(type: .expense, amount: 56_000_00, accountID: card.id, categoryID: category("Автомобиль"), date: daysAgo(300, hour: 15),
                  note: "Покупка машины", payee: "Автосалон", paymentType: .bankTransfer))
var phone = Loan(name: "Телефон в рассрочку", lender: "Магазин техники", principal: 6_000_00, annualRate: 0, termMonths: 12,
                 scheme: .differentiated, start: daysAgo(150, hour: 10), firstPayment: daysAgo(120, hour: 10), accountID: card.id, autoPay: true, color: 5)
store.save(phone)
store.addExtraPayment(to: phone.id, amount: 1_000_00, date: daysAgo(50, hour: 12))
// The phone is paid by hand from now on, and its latest payment is left unpaid.
phone = store.book.loan(phone.id)!
phone.autoPay = false
phone.handled = max(0, phone.handled - 1)
store.update { book in
    book.loans = book.loans?.map { $0.id == phone.id ? phone : $0 }
    let payments = book.records.filter { $0.loanID == phone.id && $0.note.hasPrefix("Платёж") }.sorted { $0.date < $1.date }
    if let last = payments.last { book.records.removeAll { $0.id == last.id } }
}

// MARK: Save

// A fresh file carries no trace of what the script removed along the way.
store.update(tracked: false) { $0.deleted = nil }

let output = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "TestData/Hamyon-тестовые-данные-год.json")
let data = try store.backupData()
try data.write(to: output, options: .atomic)

let result = try Store.decode(data)
print("Файл: \(output.path)")
print("Размер: \(data.count / 1024) КБ")
print("Записей: \(result.records.count), с \(result.records.map(\.date).min()!.shortDate) по \(result.records.map(\.date).max()!.shortDate)")
print("Счетов: \(result.accounts.count), бюджетов: \(result.budgets.count), платежей: \(result.planned.count), целей: \(result.goals.count), долгов: \(result.debts.count), кредитов: \(result.allLoans.count)")
for account in result.sortedAccounts(includeArchived: true) {
    print("  \(account.name): \(Money.format(result.balance(of: account.id), account.currency, masked: false))")
}
print("Общий баланс: \(Money.format(result.totalBalance(), result.baseCurrency, masked: false))")
print("К оплате сейчас: платежей \(result.duePayments().count), кредитов \(result.dueLoans().count)")
