import Foundation

/// What the home-screen widgets show. The app writes it into the shared app group folder after every change;
/// the widgets only read it, so they never open the book itself and the money stays on this device.
/// Amounts are already formatted (and masked when the user hides amounts or locks the app).
struct WidgetSnapshot: Codable, Equatable {
    static let groupID = "group.com.azizov.hamyon"

    struct Payment: Codable, Equatable {
        var name: String
        var when: String
        var amount: String
        var overdue: Bool
        var income: Bool
        /// The day itself and its name without "today" and its neighbours; nil in files of older builds.
        var day: Date?
        var dayName: String?
    }

    struct Budget: Codable, Equatable {
        var name: String
        /// 0...1+, the share of the limit that is spent.
        var share: Double
        var left: String
        var color: Int
        var over: Bool
    }

    var isSetUp = false
    /// The language of the app, so the widgets speak it too; nil in files of older builds.
    var language: String?
    var updated = Date.distantPast
    /// The start of the day the amounts are for, and how nothing is written; nil in files of older builds.
    var day: Date?
    var zero: String?
    var currency = ""
    var balance = ""
    /// The counted balance at the end of each of the last days, oldest first, in whole units.
    var trend: [Double] = []
    var forecast = ""
    var forecastNote = ""
    var spentToday = ""
    var spentMonth = ""
    var incomeMonth = ""
    var payments: [Payment] = []
    var budgets: [Budget] = []

    /// The same on a later day, before the app was opened again: nothing is spent yet, and payments are nearer.
    func on(_ date: Date) -> WidgetSnapshot {
        guard let day, let zero else { return self }
        let calendar = Calendar(identifier: .gregorian)
        let today = calendar.startOfDay(for: date)
        guard today > day else { return self }
        var next = self
        next.spentToday = zero
        if !calendar.isDate(day, equalTo: today, toGranularity: .month) {
            next.spentMonth = zero
            next.incomeMonth = zero
        }
        for index in payments.indices {
            guard let due = payments[index].day, let name = payments[index].dayName else { continue }
            let left = calendar.dateComponents([.day], from: today, to: due).day ?? 0
            next.payments[index].overdue = left < 0
            next.payments[index].when = left < 0 ? tr("просрочен") : left == 0 ? tr("сегодня") : left == 1 ? tr("завтра") : name
        }
        return next
    }

    static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?.appendingPathComponent("widget.json")
    }

    static func load() -> WidgetSnapshot {
        guard let url, let data = try? Data(contentsOf: url) else { return WidgetSnapshot() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode(WidgetSnapshot.self, from: data)) ?? WidgetSnapshot()
    }

    func save() {
        guard let url = Self.url else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(self) else { return }
        try? data.write(to: url, options: .atomic)
    }

    /// A made-up set for the widget gallery and for the moment before the app has written anything.
    static var sample: WidgetSnapshot { WidgetSnapshot(
        isSetUp: true, updated: .now, currency: tr("смн"), balance: tr("12 480 смн"),
        trend: [9800, 10200, 9900, 10600, 11100, 10900, 11800, 12200, 11900, 12480],
        forecast: tr("9 300 смн"), forecastNote: tr("к концу месяца"),
        spentToday: tr("145 смн"), spentMonth: tr("3 210 смн"), incomeMonth: tr("6 000 смн"),
        payments: [
            Payment(name: tr("Аренда"), when: tr("завтра"), amount: tr("2 500 смн"), overdue: false, income: false),
            Payment(name: tr("Интернет"), when: tr("через 4 дня"), amount: tr("120 смн"), overdue: false, income: false),
            Payment(name: tr("Зарплата"), when: tr("через неделю"), amount: tr("6 000 смн"), overdue: false, income: true),
        ],
        budgets: [
            Budget(name: tr("Еда"), share: 0.62, left: tr("осталось 950 смн"), color: 0, over: false),
            Budget(name: tr("Транспорт"), share: 0.35, left: tr("осталось 390 смн"), color: 2, over: false),
            Budget(name: tr("Кафе"), share: 1.1, left: tr("превышено на 60 смн"), color: 5, over: true),
        ]) }
}
