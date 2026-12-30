import Foundation
import StoreKit
import StoreKitTest
import Testing
@testable import Hamyon

/// Buying through the App Store, against the local products of `Hamyon.storekit`.
@Suite(.serialized)
struct PlusShopTests {
    private func session() throws -> SKTestSession {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let session = try SKTestSession(contentsOf: root.appending(path: "Hamyon.storekit"))
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        return session
    }

    /// The local App Store answers with a delay: asks again until it has caught up.
    private func settle(_ shop: PlusShop, _ done: (PlusShop) -> Bool) async {
        for _ in 0..<40 {
            await shop.refresh()
            if done(shop) { return }
            try? await Task.sleep(for: .milliseconds(250))
        }
    }

    @Test func pricesComeYearFirst() async throws {
        let session = try session()
        let shop = PlusShop(entitlements: Entitlements())
        await shop.loadPrices()
        #expect(shop.prices == .ready)
        #expect(shop.products.map(\.id) == [PlusShop.yearID, PlusShop.monthID])
        session.clearTransactions()
    }

    @Test func buyingTurnsPlusOnAndCancellingKeepsTheTerm() async throws {
        let session = try session()
        let rights = Entitlements()
        let shop = PlusShop(entitlements: rights)
        await shop.refresh()
        #expect(!rights.isPlus)

        await shop.loadPrices()
        let month = try #require(shop.products.last)
        let bought = await shop.finish(try await month.purchase())
        #expect(bought)
        #expect(rights.isPlus)
        #expect(shop.plan?.productID == PlusShop.monthID)
        #expect(shop.plan?.renews == true)

        // Cancelled: it works to the end of the term and does not renew.
        let paid = try #require(session.allTransactions().first)
        try session.disableAutoRenewForTransaction(identifier: paid.identifier)
        await settle(shop) { $0.plan?.renews == false }
        #expect(rights.isPlus)
        #expect(shop.plan?.renews == false)

        session.clearTransactions()
    }

    @Test func cancelledFreeMonthKeepsItsTerm() async throws {
        let session = try session()
        let rights = Entitlements()
        let shop = PlusShop(entitlements: rights)
        await shop.loadPrices()
        #expect(shop.trialIDs == Set(PlusShop.productIDs))

        let year = try #require(shop.products.first)
        #expect(await shop.finish(try await year.purchase()))
        #expect(rights.isPlus)
        #expect(shop.plan?.isTrial == true)
        #expect(shop.plan?.nextID == PlusShop.yearID)
        // The free term is a month, though the subscription is for a year.
        let until = try #require(shop.plan?.until)
        #expect((27...32).contains(until.timeIntervalSinceNow / 86_400))

        // Cancelled at once: everything works to the end of the same month.
        let begun = try #require(session.allTransactions().first)
        try session.disableAutoRenewForTransaction(identifier: begun.identifier)
        await settle(shop) { $0.plan?.renews == false }
        #expect(rights.isPlus)
        #expect(shop.plan?.isTrial == true)
        #expect(shop.plan?.renews == false)
        #expect(shop.plan?.until == until)
        session.clearTransactions()
    }

    @Test func cancelledFreeMonthEndsUnpaidAndIsNotOfferedAgain() async throws {
        let session = try session()
        // A month passes in a few seconds.
        session.timeRate = .oneRenewalEveryTwoSeconds
        let rights = Entitlements()
        let shop = PlusShop(entitlements: rights)
        await shop.loadPrices()
        #expect(!shop.trialIDs.isEmpty)
        let begun = try await session.buyProduct(identifier: PlusShop.yearID)
        try session.disableAutoRenewForTransaction(identifier: UInt(begun.id))
        await settle(shop) { $0.plan != nil }
        #expect(rights.isPlus)
        #expect(shop.plan?.isTrial == true)
        await settle(shop) { $0.plan == nil && $0.trialIDs.isEmpty }
        #expect(!rights.isPlus)
        #expect(shop.trialIDs.isEmpty)
        #expect(session.allTransactions().count == 1)
        session.clearTransactions()
    }

    @Test func freeMonthTurnsIntoAPaidOne() async throws {
        let session = try session()
        let rights = Entitlements()
        let shop = PlusShop(entitlements: rights)
        await shop.loadPrices()
        let month = try #require(shop.products.last)
        #expect(await shop.finish(try await month.purchase()))
        #expect(shop.plan?.isTrial == true)

        try session.forceRenewalOfSubscription(productIdentifier: PlusShop.monthID)
        await settle(shop) { $0.plan?.isTrial == false }
        #expect(rights.isPlus)
        #expect(shop.plan?.isTrial == false)
        #expect(shop.plan?.renews == true)
        #expect(session.allTransactions().count == 2)
        session.clearTransactions()
    }

    @Test func endOfTermTurnsPlusOff() async throws {
        let session = try session()
        // A month passes in a few seconds.
        session.timeRate = .oneRenewalEveryTwoSeconds
        let rights = Entitlements()
        let shop = PlusShop(entitlements: rights)
        let paid = try await session.buyProduct(identifier: PlusShop.monthID)
        try session.disableAutoRenewForTransaction(identifier: UInt(paid.id))
        await settle(shop) { $0.plan != nil }
        #expect(rights.isPlus)
        await settle(shop) { $0.plan == nil }
        #expect(!rights.isPlus)
        session.clearTransactions()
    }

    @Test func refundTurnsPlusOff() async throws {
        let session = try session()
        let rights = Entitlements()
        let shop = PlusShop(entitlements: rights)
        let transaction = try await session.buyProduct(identifier: PlusShop.yearID)
        await settle(shop) { $0.plan != nil }
        #expect(rights.isPlus)
        try session.refundTransaction(identifier: UInt(transaction.id))
        await settle(shop) { $0.plan == nil }
        #expect(!rights.isPlus)
        session.clearTransactions()
    }

    @Test func savingOfAYear() {
        #expect(PlusShop.yearSaving(year: 15, month: 2) == 37)
        #expect(PlusShop.yearSaving(year: 24, month: 2) == nil)
        #expect(PlusShop.yearSaving(year: 30, month: 2) == nil)
    }
}
