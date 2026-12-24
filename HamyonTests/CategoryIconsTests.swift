import SwiftUI
import Testing
@testable import Hamyon

struct CategoryIconsTests {
    @Test func everyIconExistsOnce() {
        let symbols = CategoryIcons.groups.flatMap { $0.icons.map(\.symbol) }
        #expect(Set(symbols).count == symbols.count)
        for symbol in symbols + DefaultData.categories().map(\.icon) {
            #if os(macOS)
            #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil, "\(symbol)")
            #else
            #expect(UIImage(systemName: symbol) != nil, "\(symbol)")
            #endif
        }
    }

    @Test func startingIconsCanBePicked() {
        let symbols = Set(CategoryIcons.groups.flatMap { $0.icons.map(\.symbol) })
        for category in DefaultData.categories() { #expect(symbols.contains(category.icon), "\(category.name)") }
    }

    @Test(arguments: [("Животные", "pawprint.fill"), ("Корм для кота", "pawprint.fill"), ("Пёсик", "dog.fill"), ("Газ", "flame.fill"),
                      ("Газета", "newspaper.fill"), ("Садик", "figure.and.child.holdinghands"), ("Стоматолог", "mouth.fill"),
                      ("Страховка машины", "shield.fill")])
    func nameGivesIcon(name: String, icon: String) {
        #expect(CategoryIcons.best(for: name) == icon)
        #expect(CategoryIcons.suggestions(for: name).first == icon)
    }

    @Test func unfinishedWordOnlyOffers() {
        #expect(CategoryIcons.suggestions(for: "жив").contains("pawprint.fill"))
        #expect(CategoryIcons.best(for: "жив") == nil)
        // "Котлеты" are not a cat, and nothing is made up for an unknown word.
        #expect(!CategoryIcons.suggestions(for: "Котлеты").contains("cat.fill"))
        #expect(CategoryIcons.suggestions(for: "  ").isEmpty)
        #expect(CategoryIcons.best(for: "Ъыъ") == nil)
    }
}
