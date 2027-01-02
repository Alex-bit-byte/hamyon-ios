import Foundation

/// Money in minor units (dirams, cents). Every currency here has two decimals.
typealias Minor = Int64

nonisolated enum RecordType: String, Codable, CaseIterable, Identifiable {
    case expense, income, transfer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .expense: tr("Расход")
        case .income: tr("Доход")
        case .transfer: tr("Перевод")
        }
    }
}

nonisolated enum AccountKind: String, Codable, CaseIterable, Identifiable {
    case cash, current, card, savings, credit, loan, investment, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cash: tr("Наличные")
        case .current: tr("Текущий счёт")
        case .card: tr("Карта")
        case .savings: tr("Сбережения")
        case .credit: tr("Кредитная карта")
        case .loan: tr("Кредит")
        case .investment: tr("Инвестиции")
        case .other: tr("Другое")
        }
    }

    var icon: String {
        switch self {
        case .cash: "banknote"
        case .current: "building.columns"
        case .card: "creditcard"
        case .savings: "banknote.fill"
        case .credit: "creditcard.trianglebadge.exclamationmark"
        case .loan: "percent"
        case .investment: "chart.line.uptrend.xyaxis"
        case .other: "wallet.bifold"
        }
    }
}

nonisolated enum PaymentType: String, Codable, CaseIterable, Identifiable {
    case cash, debitCard, creditCard, bankTransfer, mobile, web, voucher

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cash: tr("Наличными")
        case .debitCard: tr("Дебетовой картой")
        case .creditCard: tr("Кредитной картой")
        case .bankTransfer: tr("Банковским переводом")
        case .mobile: tr("С телефона")
        case .web: tr("Онлайн")
        case .voucher: tr("Сертификатом")
        }
    }
}

nonisolated enum RecordStatus: String, Codable, CaseIterable, Identifiable {
    case cleared, pending, reconciled

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cleared: tr("Проведена")
        case .pending: tr("Ожидает")
        case .reconciled: tr("Сверена")
        }
    }
}

nonisolated struct Currency: Codable, Hashable, Identifiable {
    var code: String
    /// How much of the base currency one unit of this currency is worth. The base currency has 1.
    var rate: Decimal

    var id: String { code }
    /// When this was last changed on any device (set by `Store`); nil in files from before sync.
    var modified: Date?
}

nonisolated struct Account: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var kind: AccountKind = .cash
    var currency: String
    var initialBalance: Minor = 0
    /// Index into `AppColors.all`.
    var color: Int = 0
    var excludedFromStats = false
    var archived = false
    var order = 0
    /// When this was last changed on any device (set by `Store`); nil in files from before sync.
    var modified: Date?
}

nonisolated enum CategoryKind: String, Codable, CaseIterable, Identifiable {
    case expense, income

    var id: String { rawValue }
    var title: String { self == .expense ? tr("Расходы") : tr("Доходы") }
}

nonisolated struct Category: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var parentID: UUID?
    var kind: CategoryKind = .expense
    var icon: String
    var color: Int
    var hidden = false
    /// When this was last changed on any device (set by `Store`); nil in files from before sync.
    var modified: Date?
}

nonisolated struct Record: Codable, Hashable, Identifiable {
    var id = UUID()
    var type: RecordType
    /// Always positive; the type gives the direction.
    var amount: Minor
    var accountID: UUID
    /// Transfers only: where the money went.
    var toAccountID: UUID?
    /// Transfers between currencies: the amount that arrived. Nil means the same as `amount`.
    var toAmount: Minor?
    var categoryID: UUID?
    var date: Date
    var note = ""
    var payee = ""
    var labelIDs: [UUID] = []
    var paymentType: PaymentType = .cash
    var status: RecordStatus = .cleared
    var plannedPaymentID: UUID?
    var debtID: UUID?
    /// Paid in another currency than the account's: what was paid, in that currency.
    /// `amount` then holds the same money converted to the account's currency.
    var originalAmount: Minor?
    var originalCurrency: String?
    /// A payment on a loan, or the money it paid out.
    var loanID: UUID?
    /// Money put into a savings goal from an account, or taken back out of it.
    var goalID: UUID?
    /// File names of attached photos (see `PhotoStore`). Nil for records without any.
    var photos: [String]?

    var photoNames: [String] { photos ?? [] }

    static let maxLabels = 5
    static let maxPhotos = 3
    /// How much of the base currency one unit of the account's currency was worth when the record was made.
    /// Nil for the base currency and for older records, which count at today's rate.
    var rate: Decimal?
    /// When this was last changed on any device (set by `Store`); nil in files from before sync.
    var modified: Date?
}

nonisolated struct RecordLabel: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var color: Int = 0
    var archived = false
    /// When this was last changed on any device (set by `Store`); nil in files from before sync.
    var modified: Date?
}

nonisolated struct RecordTemplate: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var type: RecordType = .expense
    var amount: Minor = 0
    var accountID: UUID?
    var toAccountID: UUID?
    var categoryID: UUID?
    var payee = ""
    var note = ""
    var labelIDs: [UUID] = []
    var paymentType: PaymentType = .cash
    /// When this was last changed on any device (set by `Store`); nil in files from before sync.
    var modified: Date?
}

nonisolated enum BudgetPeriod: String, Codable, CaseIterable, Identifiable {
    case week, month, year, once

    var id: String { rawValue }

    var title: String {
        switch self {
        case .week: tr("Неделя")
        case .month: tr("Месяц")
        case .year: tr("Год")
        case .once: tr("Разовый")
        }
    }
}

nonisolated struct Budget: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    /// In the base currency.
    var amount: Minor
    var period: BudgetPeriod = .month
    /// `.once` only.
    var start: Date?
    var end: Date?
    /// Empty means every expense category.
    var categoryIDs: [UUID] = []
    /// Empty means every account.
    var accountIDs: [UUID] = []
    /// Empty means no label filter.
    var labelIDs: [UUID] = []
    /// Warn from this share of the budget, in percent.
    var alertPercent = 80
    var color: Int = 0
    /// When this was last changed on any device (set by `Store`); nil in files from before sync.
    var modified: Date?
}

nonisolated enum RepeatUnit: String, Codable, CaseIterable, Identifiable {
    case none, day, week, month, year

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: tr("Не повторять")
        case .day: tr("Каждый день")
        case .week: tr("Каждую неделю")
        case .month: tr("Каждый месяц")
        case .year: tr("Каждый год")
        }
    }

    /// After a number: "Каждые 2 нед."
    var short: String {
        switch self {
        case .none: ""
        case .day: tr("дн.")
        case .week: tr("нед.")
        case .month: tr("мес.")
        case .year: tr("г.")
        }
    }
}

nonisolated struct PlannedPayment: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var type: RecordType = .expense
    var amount: Minor
    var accountID: UUID
    var toAccountID: UUID?
    var categoryID: UUID?
    var startDate: Date
    var repeatUnit: RepeatUnit = .month
    var repeatEvery = 1
    /// Stop after this date. Nil means forever.
    var endDate: Date?
    /// Creates the record by itself on the due date instead of waiting for a confirmation.
    var autoConfirm = false
    var payee = ""
    var note = ""
    var labelIDs: [UUID] = []
    var paymentType: PaymentType = .cash
    /// How many occurrences have been confirmed or skipped. The next one is occurrence number `handled`.
    var handled = 0
    var remind = false
    /// Which reminders to send; nil means yes (older files).
    var remindDayBefore: Bool?
    var remindOnDay: Bool?
    /// Time of day for both reminders, in minutes after midnight; nil means 09:00.
    var remindMinutes: Int?

    var remindsDayBefore: Bool { remindDayBefore ?? true }
    var remindsOnDay: Bool { remindOnDay ?? true }
    var reminderMinutes: Int { remindMinutes ?? 9 * 60 }
    /// When this was last changed on any device (set by `Store`); nil in files from before sync.
    var modified: Date?
}

nonisolated enum GoalState: String, Codable, CaseIterable, Identifiable {
    case active, paused, reached

    var id: String { rawValue }

    var title: String {
        switch self {
        case .active: tr("Активные")
        case .paused: tr("На паузе")
        case .reached: tr("Достигнутые")
        }
    }
}

nonisolated struct GoalEntry: Codable, Hashable, Identifiable {
    var id = UUID()
    var date: Date
    /// Negative when money was taken back.
    var amount: Minor
}

nonisolated struct Goal: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    /// In the base currency.
    var target: Minor
    var saved: Minor = 0
    var desiredDate: Date?
    var icon = "star.fill"
    var color: Int = 0
    var note = ""
    var state: GoalState = .active
    /// Every time money was put aside or taken back; `saved` is their sum. Nil in goals nothing was added to.
    var deposits: [GoalEntry]?
    /// When this was last changed on any device (set by `Store`); nil in files from before sync.
    var modified: Date?
}

nonisolated enum DebtDirection: String, Codable, CaseIterable, Identifiable {
    /// I gave money and wait for it back.
    case lent
    /// I took money and have to pay it back.
    case borrowed

    var id: String { rawValue }

    var title: String { self == .lent ? tr("Мне должны") : tr("Я должен") }
    var verb: String { self == .lent ? tr("Дал в долг") : tr("Взял в долг") }
}

nonisolated enum DebtState: String, Codable, CaseIterable, Identifiable {
    case active, closed, forgiven

    var id: String { rawValue }
}

nonisolated struct Debt: Codable, Hashable, Identifiable {
    var id = UUID()
    var direction: DebtDirection
    var person: String
    var note = ""
    var accountID: UUID
    /// In the account's currency.
    var amount: Minor
    var date: Date
    var dueDate: Date?
    var state: DebtState = .active
    /// When it was closed or forgiven; nil while it is open and in older files.
    var settledAt: Date?
    /// When this was last changed on any device (set by `Store`); nil in files from before sync.
    var modified: Date?
}

nonisolated enum DashboardWidget: String, Codable, CaseIterable, Identifiable {
    case balanceTrend, lastRecords, spending, cashFlow, planned, budgets, goals
    /// Never saved in the book, see `home(_:frequentAt:)`.
    case frequent

    var id: String { rawValue }

    var title: String {
        switch self {
        case .balanceTrend: tr("Карусель графиков")
        case .lastRecords: tr("Последние записи")
        case .spending: tr("Куда ушли деньги")
        case .cashFlow: tr("Приход и уход")
        case .planned: tr("Ближайшие платежи")
        case .budgets: tr("Бюджеты")
        case .goals: tr("Цели")
        case .frequent: tr("Частые траты")
        }
    }

    var icon: String {
        switch self {
        case .balanceTrend: "chart.line.uptrend.xyaxis"
        case .lastRecords: "list.bullet.rectangle"
        case .spending: "chart.pie"
        case .cashFlow: "chart.bar"
        case .planned: "calendar.badge.clock"
        case .budgets: "gauge.with.dots.needle.33percent"
        case .goals: "flag"
        case .frequent: "bolt"
        }
    }
}

nonisolated enum LoanScheme: String, Codable, CaseIterable, Identifiable {
    /// Equal payments: interest shrinks, the share of the debt grows.
    case annuity
    /// A fixed share of the debt each month plus interest on what is left: payments shrink.
    case differentiated

    var id: String { rawValue }

    var title: String { self == .annuity ? tr("Аннуитетный") : tr("Дифференцированный") }
    var hint: String {
        self == .annuity ? tr("Платёж одинаковый каждый месяц") : tr("Платёж уменьшается с каждым месяцем")
    }
}

/// Money paid ahead of the schedule. The term stays, the payments get smaller.
nonisolated struct LoanExtraPayment: Codable, Hashable, Identifiable {
    var id = UUID()
    var date: Date
    var amount: Minor
    /// How many payments were recorded when it was made; nil in older files, where only the date counts.
    var afterPayments: Int?
}

nonisolated struct Loan: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    /// The bank or the person.
    var lender = ""
    /// In the currency of `accountID`.
    var principal: Minor
    /// Percent per year, as the user types it: 18.5.
    var annualRate: Decimal
    var termMonths: Int
    var scheme: LoanScheme = .annuity
    /// The day the money was received.
    var start: Date
    /// Date of the first payment; the others fall on the same day of the following months.
    var firstPayment: Date
    /// The account the payments come out of.
    var accountID: UUID
    var note = ""
    /// The monthly payment the bank really takes, when it differs from the calculated one. Annuity loans only.
    var customPayment: Minor?
    /// How many payments are recorded.
    var handled = 0
    var extras: [LoanExtraPayment] = []
    var remind = false
    /// Records each payment by itself on its date instead of waiting for a confirmation.
    var autoPay = false
    var color: Int = 0
    /// When this was last changed on any device (set by `Store`); nil in files from before sync.
    var modified: Date?
}

/// One thing to buy.
nonisolated struct ShoppingItem: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    /// As the user wrote it: "2 л", "10 шт".
    var quantity = ""
    /// For the whole quantity, in the base currency.
    var price: Minor?
    var done = false
}

/// A shopping list with what it remembers: names used before, the staples and the last prices.
nonisolated struct ShoppingList: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    /// An SF Symbol name; it also picks the colour.
    var icon = "cart.fill"
    var items: [ShoppingItem] = []
    /// Names added before, newest first: the suggestions come from here.
    var history: [String] = []
    /// What is always bought.
    var staples: [ShoppingItem] = []
    /// The last price and the number of purchases by the lowercased name.
    var prices: [String: Minor] = [:]
    var bought: [String: Int] = [:]
    /// When this was last changed on any device (set by `Store`); nil in files from before sync.
    var modified: Date?
}

/// Everything the user owns, saved as one JSON file.
nonisolated struct Book: Codable, Equatable {
    /// The file format this build writes and can read. Raise it whenever a new field or enum case
    /// would make an older build misread the file; older builds then ask for an update instead.
    static let currentVersion = 2
    var version = Book.currentVersion
    var baseCurrency = "TJS"
    var currencies: [Currency] = [Currency(code: "TJS", rate: 1)]
    var accounts: [Account] = []
    var categories: [Category] = []
    var records: [Record] = []
    var labels: [RecordLabel] = []
    var templates: [RecordTemplate] = []
    var budgets: [Budget] = []
    var planned: [PlannedPayment] = []
    var goals: [Goal] = []
    var debts: [Debt] = []
    var widgets: [DashboardWidget] = [.balanceTrend, .lastRecords, .spending, .planned, .budgets]
    var isSetUp = false
    /// Optional so files saved before loans existed still load.
    var loans: [Loan]?
    /// Shopping lists. Optional so older builds open the file without it, and the format number stays.
    var shopping: [ShoppingList]?
    /// What was deleted and when, so another device does not bring it back.
    var deleted: [Tombstone]?
}
