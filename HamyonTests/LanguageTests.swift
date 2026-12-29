import Foundation
import Testing
@testable import Hamyon

/// The language is one for the whole app, so these run one after another and put Russian back.
@MainActor @Suite(.serialized) struct LanguageTests {
    private func speaking(_ language: AppLanguage, _ check: () throws -> Void) rethrows {
        let before = Language.shared.current
        Language.shared.use(language)
        defer { Language.shared.use(before) }
        try check()
    }

    @Test func wishedLanguageIsFound() {
        #expect(AppLanguage.best(of: ["en-US", "ru-RU"]) == .en)
        #expect(AppLanguage.best(of: ["ru-TJ"]) == .ru)
        #expect(AppLanguage.best(of: ["zh-Hans-CN", "ru"]) == .ru)
        #expect(AppLanguage.best(of: ["zh-Hans-CN"]) == .en)
        #expect(AppLanguage.best(of: []) == .en)
    }

    @Test func startingCategoriesAreTheSameInEveryLanguage() {
        let russian = DefaultData.book(base: "TJS")
        speaking(.en) {
            let english = DefaultData.book(base: "TJS")
            #expect(english.categories.map(\.id) == russian.categories.map(\.id))
            #expect(!english.categories.contains { $0.name.contains { ("а"..."я").contains($0.lowercased()) } })
            #expect(english.debtsCategoryID(.expense) == russian.debtsCategoryID(.expense))
        }
    }

    @Test func onlyUntouchedNamesFollowTheLanguage() throws {
        var book = DefaultData.book(base: "TJS")
        book.categories[1].name = "Моё"
        let mine = book.categories[1].id, other = book.categories[0].id
        speaking(.en) {
            book.translateStartingNames()
            #expect(book.category(mine)?.name == "Моё")
            #expect(book.category(other)?.name == "Groceries")
            #expect(book.accounts[0].name == "Cash")
        }
        book.translateStartingNames()
        #expect(book.category(other)?.name == "Продукты")
        #expect(book.accounts[0].name == "Наличные")
    }

    @Test func countsAgree() {
        #expect([1, 3, 5, 11, 21].map(accountsCount) == ["1 счёт", "3 счёта", "5 счетов", "11 счетов", "21 счёт"])
        speaking(.en) { #expect([1, 3].map(accountsCount) == ["1 account", "3 accounts"]) }
    }

    @Test func amountsKeepOneFormat() {
        speaking(.en) {
            let text = Money.format(150_050, "USD", masked: false)
            #expect(text.contains(",50") && !text.contains("."))
            #expect(Money.parse(Money.editable(150_050)) == 150_050)
        }
    }

    @Test func notesOfTheAppAreKnownInEveryLanguage() {
        let russian = Book.extraPaymentNote
        speaking(.en) {
            #expect(Book.extraPaymentNote != russian)
            #expect(Book.isExtraPayment(note: "\(russian): Ипотека"))
        }
        #expect(!Book.isExtraPayment(note: "Обед"))
    }
}
