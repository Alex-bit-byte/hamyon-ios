import Foundation

/// The starting categories, written for this app: a top level with a few subcategories each.
enum DefaultData {
    private struct Seed {
        let name: String
        let icon: String
        let color: Int
        var kind: CategoryKind = .expense
        var children: [(String, String)] = []
    }

    private static let seeds: [Seed] = [
        Seed(name: "Продукты", icon: "cart.fill", color: 0, children: [("Магазин у дома", "basket.fill"), ("Рынок", "carrot.fill")]),
        Seed(name: "Кафе и рестораны", icon: "fork.knife", color: 1, children: [("Кофе", "cup.and.saucer.fill"), ("Доставка еды", "takeoutbag.and.cup.and.straw.fill")]),
        Seed(name: "Жильё", icon: "house.fill", color: 2, children: [("Аренда", "key.fill"), ("Коммунальные услуги", "bolt.fill"), ("Ремонт", "hammer.fill")]),
        Seed(name: "Транспорт", icon: "bus.fill", color: 3, children: [("Такси", "car.fill"), ("Общественный транспорт", "tram.fill")]),
        Seed(name: "Автомобиль", icon: "car.side.fill", color: 4, children: [("Топливо", "fuelpump.fill"), ("Обслуживание", "wrench.and.screwdriver.fill"), ("Парковка", "parkingsign")]),
        Seed(name: "Покупки", icon: "bag.fill", color: 5, children: [("Одежда и обувь", "tshirt.fill"), ("Электроника", "desktopcomputer"), ("Для дома", "sofa.fill")]),
        Seed(name: "Связь и интернет", icon: "wifi", color: 6, children: [("Мобильная связь", "iphone"), ("Подписки", "play.rectangle.fill")]),
        Seed(name: "Здоровье", icon: "cross.case.fill", color: 7, children: [("Аптека", "pills.fill"), ("Врачи", "stethoscope")]),
        Seed(name: "Отдых", icon: "gamecontroller.fill", color: 8, children: [("Путешествия", "airplane"), ("Спорт", "figure.run"), ("Кино и события", "ticket.fill")]),
        Seed(name: "Семья и дети", icon: "figure.2.and.child.holdinghands", color: 9, children: [("Образование", "graduationcap.fill"), ("Подарки", "gift.fill")]),
        Seed(name: "Финансовые расходы", icon: "building.columns.fill", color: 10, children: [("Комиссии", "percent"), ("Налоги", "doc.text.fill"), ("Платежи по кредиту", "creditcard.fill")]),
        Seed(name: "Долги и займы", icon: "arrow.left.arrow.right", color: 11),
        Seed(name: "Прочее", icon: "square.grid.2x2.fill", color: 6),
        Seed(name: "Зарплата", icon: "briefcase.fill", color: 0, kind: .income),
        Seed(name: "Подработка", icon: "hammer.circle.fill", color: 3, kind: .income),
        Seed(name: "Подарки и помощь", icon: "gift.fill", color: 5, kind: .income),
        Seed(name: "Проценты и кешбэк", icon: "percent", color: 10, kind: .income),
        Seed(name: "Возвраты", icon: "arrow.uturn.backward.circle.fill", color: 6, kind: .income),
        Seed(name: "Долги и займы", icon: "arrow.left.arrow.right", color: 11, kind: .income),
        Seed(name: "Другой доход", icon: "plus.circle.fill", color: 2, kind: .income),
    ]

    /// The starting categories by name, parents before their children.
    static var stableCategories: [(name: String, kind: CategoryKind, parent: String?)] {
        seeds.map { ($0.name, $0.kind, nil) } + seeds.flatMap { seed in seed.children.map { ($0.0, seed.kind, seed.name) } }
    }

    static func categories() -> [Category] {
        var result: [Category] = []
        for seed in seeds {
            // The same identifiers on every device, so two devices set up apart do not double the list.
            let parent = Category(id: categoryID(seed.name, kind: seed.kind), name: seed.name, kind: seed.kind, icon: seed.icon, color: seed.color)
            result.append(parent)
            for (name, icon) in seed.children {
                result.append(Category(id: categoryID(name, kind: seed.kind, parent: seed.name), name: name, parentID: parent.id,
                                       kind: seed.kind, icon: icon, color: seed.color))
            }
        }
        return result
    }

    /// A fresh book: the base currency, one cash account and the starting categories.
    static func book(base: String) -> Book {
        var book = Book()
        book.baseCurrency = base
        book.currencies = [Currency(code: base, rate: 1)]
        book.accounts = [Account(name: "Наличные", kind: .cash, currency: base, color: 0)]
        book.categories = categories()
        book.isSetUp = true
        return book
    }

    /// Icons offered for categories, goals and accounts.
    static let icons = [
        "cart.fill", "basket.fill", "fork.knife", "cup.and.saucer.fill", "house.fill", "key.fill", "bolt.fill",
        "drop.fill", "flame.fill", "bus.fill", "car.fill", "fuelpump.fill", "airplane", "tram.fill", "bicycle",
        "bag.fill", "tshirt.fill", "gift.fill", "desktopcomputer", "iphone", "wifi", "tv.fill", "gamecontroller.fill",
        "book.fill", "graduationcap.fill", "cross.case.fill", "pills.fill", "heart.fill", "figure.run", "pawprint.fill",
        "leaf.fill", "scissors", "wrench.and.screwdriver.fill", "hammer.fill", "briefcase.fill", "building.columns.fill",
        "creditcard.fill", "banknote.fill", "percent", "chart.line.uptrend.xyaxis", "star.fill", "flag.fill",
        "music.note", "ticket.fill", "camera.fill", "sun.max.fill", "moon.fill", "sparkles", "square.grid.2x2.fill",
    ]
}
