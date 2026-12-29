import Foundation

/// The starting categories, written for this app: a top level with a few subcategories each.
/// The Russian names are the keys: the identifiers come from them in every language, the shown names from the translations.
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
            let parent = Category(id: categoryID(seed.name, kind: seed.kind), name: Language.shared.text(seed.name), kind: seed.kind, icon: seed.icon, color: seed.color)
            result.append(parent)
            for (name, icon) in seed.children {
                result.append(Category(id: categoryID(name, kind: seed.kind, parent: seed.name), name: Language.shared.text(name), parentID: parent.id,
                                       kind: seed.kind, icon: icon, color: seed.color))
            }
        }
        return result
    }

    /// The Russian names of the starting categories by their identifiers, the one for goals included.
    static var nameKeys: [UUID: String] {
        var keys = Dictionary(stableCategories.map { (categoryID($0.name, kind: $0.kind, parent: $0.parent), $0.name) }) { first, _ in first }
        for kind in CategoryKind.allCases { keys[categoryID(goalsCategoryName, kind: kind)] = goalsCategoryName }
        return keys
    }

    static func cashAccount(_ currency: String) -> Account { Account(name: tr("Наличные"), kind: .cash, currency: currency, color: 0) }

    /// A fresh book: the base currency, one cash account and the starting categories.
    static func book(base: String) -> Book {
        var book = Book()
        book.baseCurrency = base
        book.currencies = [Currency(code: base, rate: 1)]
        book.accounts = [cashAccount(base)]
        book.categories = categories()
        book.isSetUp = true
        return book
    }
}

extension Book {
    /// Puts the starting names into the language of the app. What the user renamed stays as it is.
    mutating func translateStartingNames() {
        let keys = DefaultData.nameKeys
        for index in categories.indices {
            guard let key = keys[categories[index].id], spellings(key).contains(categories[index].name) else { continue }
            categories[index].name = Language.shared.text(key)
        }
        for index in accounts.indices where spellings("Наличные").contains(accounts[index].name) { accounts[index].name = tr("Наличные") }
    }
}
