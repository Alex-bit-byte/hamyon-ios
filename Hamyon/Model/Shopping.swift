import Foundation

// Shopping lists: adding without repeats, remembering prices, counting what is bought often.
// Mirrors Shopping.kt of the Android build; the two share the file.

private let historyLimit = 30
/// From this many purchases a thing is offered for the staples.
private let frequentFrom = 3

private extension String {
    var key: String { trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
}

private extension Array where Element == ShoppingItem {
    func has(_ name: String) -> Bool { contains { $0.name.key == name.key } }
}

extension ShoppingItem {
    /// The same name, and quantities that do not contradict each other.
    func isSameThing(as other: ShoppingItem) -> Bool {
        name.key == other.name.key && (quantity == other.quantity || quantity.isEmpty || other.quantity.isEmpty)
    }
}

extension ShoppingList {
    /// Adds a thing. The same one is not added twice: a bought one comes back to the list.
    /// Without a price the last one is taken.
    func adding(_ name: String, quantity: String = "", price: Minor? = nil) -> ShoppingList {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return self }
        var list = self
        if let index = items.firstIndex(where: { $0.name.key == clean.key }) {
            if items[index].done { list.items[index].done = false }
        } else {
            list.items.append(ShoppingItem(name: clean, quantity: quantity, price: price ?? prices[clean.key]))
        }
        list.history = Array(([clean] + history.filter { $0.key != clean.key }).prefix(historyLimit))
        return list
    }

    /// A change to a thing in the list: the price is remembered, an erased one is forgotten.
    func changing(_ item: ShoppingItem) -> ShoppingList {
        var list = self
        if let index = items.firstIndex(where: { $0.id == item.id }) { list.items[index] = item }
        list.prices[item.name.key] = item.price
        return list
    }

    /// What is bought leaves the list and is counted: that is how the app learns what is taken often.
    func recorded() -> ShoppingList {
        var list = self
        for item in items where item.done {
            list.bought[item.name.key, default: 0] += 1
            if let price = item.price { list.prices[item.name.key] = price }
        }
        list.items = items.filter { !$0.done }
        return list
    }

    /// Bought often and not yet among the staples.
    var frequent: [String] {
        history.filter { (bought[$0.key] ?? 0) >= frequentFrom && !staples.has($0) }
            .sorted { (bought[$0.key] ?? 0) > (bought[$1.key] ?? 0) }
    }

    /// Puts into the staples what is not there yet.
    func keeping(_ added: [ShoppingItem]) -> ShoppingList {
        var list = self
        for item in added where !list.staples.has(item.name) {
            list.staples.append(ShoppingItem(name: item.name, quantity: item.quantity, price: item.price))
        }
        return list
    }

    /// A change to a staple: the price is remembered here too.
    func changingStaple(_ item: ShoppingItem) -> ShoppingList {
        var list = self
        if let index = staples.firstIndex(where: { $0.id == item.id }) { list.staples[index] = item }
        list.prices[item.name.key] = item.price
        return list
    }

    /// Moves the chosen staples into the list; a fresh price beats the one written in the set.
    func addingStaples(_ chosen: [ShoppingItem]) -> ShoppingList {
        chosen.reduce(self) { list, item in list.adding(item.name, quantity: item.quantity, price: list.prices[item.name.key] ?? item.price) }
    }

    func toggled(_ id: UUID) -> ShoppingList {
        var list = self
        if let index = items.firstIndex(where: { $0.id == id }) { list.items[index].done.toggle() }
        return list
    }

    /// Every name once, the newest first, no longer than the limit.
    mutating func trimHistory() {
        var seen = Set<String>()
        history = Array(history.filter { seen.insert($0.key).inserted }.prefix(historyLimit))
    }

    /// The prices of what is already in the basket.
    var doneTotal: Minor { items.filter(\.done).reduce(0) { $0 + ($1.price ?? 0) } }
}

extension Book {
    /// The last price of this thing in any of the lists.
    func priceOf(_ name: String) -> Minor? {
        shopping?.lazy.compactMap { $0.prices[name.key] }.first
    }

    func shoppingList(_ id: UUID?) -> ShoppingList? { shopping?.first { $0.id == id } }

    func updatingShopping(_ id: UUID, _ change: (ShoppingList) -> ShoppingList) -> Book {
        var book = self
        if let index = shopping?.firstIndex(where: { $0.id == id }) { book.shopping?[index] = change(shopping![index]) }
        return book
    }
}
