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
    var updated = Date.distantPast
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
    static let sample = WidgetSnapshot(
        isSetUp: true, updated: .now, currency: "смн", balance: "12 480 смн",
        trend: [9800, 10200, 9900, 10600, 11100, 10900, 11800, 12200, 11900, 12480],
        forecast: "9 300 смн", forecastNote: "к концу месяца",
        spentToday: "145 смн", spentMonth: "3 210 смн", incomeMonth: "6 000 смн",
        payments: [
            Payment(name: "Аренда", when: "завтра", amount: "2 500 смн", overdue: false, income: false),
            Payment(name: "Интернет", when: "через 4 дня", amount: "120 смн", overdue: false, income: false),
            Payment(name: "Зарплата", when: "через неделю", amount: "6 000 смн", overdue: false, income: true),
        ],
        budgets: [
            Budget(name: "Еда", share: 0.62, left: "осталось 950 смн", color: 0, over: false),
            Budget(name: "Транспорт", share: 0.35, left: "осталось 390 смн", color: 2, over: false),
            Budget(name: "Кафе", share: 1.1, left: "превышено на 60 смн", color: 5, over: true),
        ])
}
