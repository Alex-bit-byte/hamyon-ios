import Foundation
import Testing
@testable import Hamyon

@MainActor
struct ShoppingTests {
    private var list: ShoppingList { ShoppingList(name: "Продукты").adding("Молоко").adding("Хлеб") }

    @Test func sameNameIsNotAddedTwiceAndBoughtComesBack() {
        let bought = list.toggled(list.items[0].id)
        #expect(bought.adding(" молоко ").items.count == 2)
        #expect(bought.adding("молоко").items.allSatisfy { !$0.done })
    }

    @Test func totalCountsOnlyBoughtAndNamesStayInHistory() {
        var priced = list
        for index in priced.items.indices { priced.items[index].price = 500 }
        let bought = priced.toggled(priced.items[0].id)
        #expect(bought.doneTotal == 500)
        let left = bought.recorded()
        #expect(left.items.map(\.name) == ["Хлеб"])
        #expect(left.history == ["Хлеб", "Молоко"])
    }

    @Test func priceIsRememberedForTheNextTime() {
        var milk = list.items[0]
        milk.price = 700
        let priced = list.changing(milk)
        let next = priced.toggled(priced.items[0].id).recorded().adding("молоко")
        #expect(next.items.last?.price == 700)
    }

    @Test func erasedPriceIsForgotten() {
        var milk = list.items[0]
        milk.price = 700
        var priced = list.changing(milk)
        milk.price = nil
        priced = priced.changing(milk)
        #expect(priced.prices["молоко"] == nil)
    }

    @Test func oftenBoughtIsOfferedUntilKept() {
        var often = list
        for _ in 0..<3 {
            often = often.adding("Молоко")
            often = often.toggled(often.items.first { $0.name == "Молоко" }!.id).recorded()
        }
        #expect(often.frequent == ["Молоко"])
        let kept = often.keeping([ShoppingItem(name: "Молоко", quantity: "2 л")])
        #expect(kept.frequent.isEmpty)
        #expect(kept.addingStaples(kept.staples).items.first { $0.name == "Молоко" }?.quantity == "2 л")
    }

    @Test func listSurvivesFileAndOldFileHasNone() throws {
        let book = Book(shopping: [list])
        let encoder = JSONEncoder()
        let data = try encoder.encode(book)
        #expect(try JSONDecoder().decode(Book.self, from: data) == book)
        #expect(try JSONDecoder().decode(Book.self, from: encoder.encode(Book())).shopping == nil)
    }

    @Test func deletedListDoesNotComeBackAsAlive() {
        var before = Book(shopping: [list])
        before.track(changesFrom: Book(), now: Date(timeIntervalSince1970: 1_000_000))
        #expect(before.shopping?.first?.modified != nil)
        var after = before
        after.shopping = []
        after.track(changesFrom: before, now: Date(timeIntervalSince1970: 1_000_100))
        #expect(after.deleted?.contains { $0.kind == "shopping" } == true)
    }

    @Test func priceIsSharedBetweenLists() {
        var milk = list.items[0]
        milk.price = 700
        let book = Book(shopping: [list.changing(milk), ShoppingList(name: "Дом")])
        #expect(book.priceOf(" Молоко ") == 700)
    }
}
