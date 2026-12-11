//
//  MoneyAndLockTests.swift
//  GlidTests
//

import Foundation
import Testing
@testable import Glid

/// The history shows the last 6 months, a pending payment whatever its age.
@MainActor
struct HistoryLimitTests {
    private let now = Date.now

    private func transaction(_ id: String, daysAgo: Double, status: WalletTransaction.Status = .completed) -> WalletTransaction {
        WalletTransaction(
            id: id, kind: .received, address: "bc1qexample", date: now.addingTimeInterval(-daysAgo * 86_400), amountUSD: 10, status: status
        )
    }

    @Test func theCutoffIsAboutSixMonthsAgo() {
        let days = Date.now.timeIntervalSince(PriceHistory.cutoff) / 86_400
        #expect((180...186).contains(days))
    }

    @Test func onlyTheLastSixMonthsAreShown() {
        let cutoff = now.addingTimeInterval(-182 * 86_400)
        let shown = WalletTransaction.inHistory(
            [transaction("new", daysAgo: 1), transaction("edge", daysAgo: 181), transaction("old", daysAgo: 183), transaction("older", daysAgo: 900)],
            after: cutoff
        )
        #expect(shown.map(\.id) == ["new", "edge"])
    }

    @Test func aPendingPaymentIsAlwaysShown() {
        let cutoff = now.addingTimeInterval(-182 * 86_400)
        let shown = WalletTransaction.inHistory(
            [transaction("stuck", daysAgo: 400, status: .pending), transaction("old", daysAgo: 400)], after: cutoff
        )
        #expect(shown.map(\.id) == ["stuck"])
    }

    @Test func aTransactionAtTheCutoffItselfIsLeftOut() {
        #expect(WalletTransaction.inHistory([transaction("exact", daysAgo: 10)], after: now.addingTimeInterval(-10 * 86_400)).isEmpty)
    }
}

/// The wait after wrong PINs: none for the first ones, then 30 seconds, doubling, up to a quarter of an hour.
@MainActor
struct WrongPinWaitTests {
    private let limit = DevSettings.wrongPINsBeforeWait

    @Test func thereIsNoWaitBeforeTheLimit() {
        for attempts in 0..<limit { #expect(AppLock.waitAfter(failedAttempts: attempts) == 0) }
    }

    @Test func theWaitStartsAtThirtySecondsAndDoubles() {
        #expect(AppLock.waitAfter(failedAttempts: limit) == 30)
        #expect(AppLock.waitAfter(failedAttempts: limit + 1) == 60)
        #expect(AppLock.waitAfter(failedAttempts: limit + 2) == 120)
        #expect(AppLock.waitAfter(failedAttempts: limit + 3) == 240)
    }

    @Test func theWaitStopsAtAQuarterOfAnHour() {
        #expect(AppLock.waitAfter(failedAttempts: limit + 20) == 15 * 60)
        #expect(AppLock.waitAfter(failedAttempts: 10_000) == 15 * 60)
    }

    @Test func theWaitNeverShrinks() {
        let waits = (0..<(limit + 30)).map { AppLock.waitAfter(failedAttempts: $0) }
        #expect(waits == waits.sorted())
    }
}

/// The text an address arrives as: typed, pasted or scanned.
struct BitcoinAddressTests {
    private static let native = "bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu"
    private static let legacy = "1BvBMSEYstWetqTFn5Au4m4GFg7xJaNVN2"
    private static let scriptHash = "3J98t1WpEZ73CNmQviecrnyiWrnqRhWNLy"

    @Test(arguments: [
        ("bitcoin:\(native)", native),
        ("BITCOIN:\(native)", native),
        ("bitcoin:\(native)?amount=0.001&label=Coffee", native),
        ("  \(native)\n", native),
        (native, native),
        ("", "")
    ])
    func theAddressIsTakenOutOfAPaymentLink(text: String, address: String) {
        #expect(BitcoinAddress.extract(from: text) == address)
    }

    @Test(arguments: [native, legacy, scriptHash, native.uppercased(), "bitcoin:\(native)?amount=1"])
    func addressesOfTheRightShapeLookValid(text: String) {
        #expect(BitcoinAddress.looksValid(text))
    }

    @Test(arguments: [
        "",
        "hello",
        // Too short, and too long.
        "bc1qcr8te4",
        native + "qqqqqqqqqqqqqqqqqqqqqq",
        // Mixed case is not a bech32 address.
        "Bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu",
        // A character bech32 doesn't have (b, i, o, 1 after the prefix).
        "bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyb",
        // A character base58 doesn't have (0, O, I, l).
        "1BvBMSEYstWetqTFn5Au4m4GFg7xJaNVN0",
        // A test network's address.
        "tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx"
    ])
    func otherTextDoesNot(text: String) {
        #expect(!BitcoinAddress.looksValid(text))
    }
}

/// Amounts are held in dollars and shown in the chosen currency at today's prices: the same bitcoin is worth the same in each.
@MainActor
struct CurrencyConversionTests {
    /// A store with the mock's prices: 1 BTC is 100,000 USD, 92,000 EUR, 79,000 GBP and 15,500,000 JPY.
    private let store = WalletStore(repository: MockWalletRepository())

    private func money(_ code: String) -> DisplayMoney { DisplayMoney(code: code, store: store) }

    @Test func dollarsStayAsTheyAre() {
        #expect(money("USD").amount(1_234.56) == 1_234.56)
    }

    @Test func oneBitcoinIsWorthItsPriceInEachCurrency() {
        let oneBTCInUSD = store.usdPerBTC
        #expect(money("EUR").amount(oneBTCInUSD) == 92_000)
        #expect(money("GBP").amount(oneBTCInUSD) == 79_000)
        #expect(money("JPY").amount(oneBTCInUSD) == 15_500_000)
    }

    @Test func goingThereAndBackGivesTheSameDollars() {
        for code in ["EUR", "GBP", "CAD", "CHF", "AUD", "JPY"] {
            let currency = Currency.named(code)
            let back = store.usd(from: store.amount(fromUSD: 1_234.56, in: currency), in: currency)
            #expect(abs(back - 1_234.56) < Decimal(string: "0.0000001")!, "\(code)")
        }
    }

    @Test func aCurrencyWithNoPriceShowsDollars() {
        #expect(money("XYZ").currency.code == "USD")
        #expect(money("XYZ").amount(50) == 50)
    }

    @Test func theYenHasNoDecimals() {
        let yen = money("JPY")
        #expect(yen.currency.fractionDigits == 0)
        // One dollar is 155 yen at the mock's prices, with nothing after it.
        #expect(yen.wholeAndFraction(1) == (155, 0))
        #expect(yen.format(100_000) == "¥15,500,000")
    }

    @Test func aRoundedAmountIsRoundedOnceToTheNearestCent() {
        let dollars = money("USD")
        #expect(dollars.wholeAndFraction(12_708.996) == (12_709, 0))
        #expect(dollars.wholeAndFraction(12_708.994) == (12_708, 99))
        #expect(dollars.wholeAndFraction(0) == (0, 0))
        #expect(dollars.format(12_708.48) == "$12,708.48")
        #expect(money("EUR").format(100_000) == "€92,000.00")
    }

    private func transaction(pricesAtTime: [String: Decimal]?) -> WalletTransaction {
        var transaction = WalletTransaction(
            id: "tx", kind: .sent, address: "bc1qexample", date: .now, amountUSD: 50_000, status: .completed,
            chain: .init(amountBTC: 0.5, feeBTC: 0.0001, feeUSD: 10, txid: "tx")
        )
        transaction.pricesAtTime = pricesAtTime
        return transaction
    }

    @Test func aTransactionIsWorthWhatItWasWhenItHappened() {
        let sent = transaction(pricesAtTime: ["EUR": 60_000])
        #expect(money("EUR").amount(of: sent) == 30_000)
        #expect(money("EUR").feeAmount(of: sent) == 6)
    }

    @Test func withNoPriceAtTheTimeItIsAtTodaysPrice() {
        let sent = transaction(pricesAtTime: nil)
        // 50,000 dollars is half a bitcoin at the mock's price, which is 46,000 euros.
        #expect(money("EUR").amount(of: sent) == 46_000)
        // And a price for another currency only is no price for this one.
        #expect(money("EUR").amount(of: transaction(pricesAtTime: ["GBP": 1])) == 46_000)
    }

    @Test func theTotalIsTheAmountAndTheFeeAsShown() {
        // 0.5 BTC and a fee of 0.0001 at 60,000: 30,000 and 6.
        #expect(money("EUR").totalAmount(of: transaction(pricesAtTime: ["EUR": 60_000])) == 30_006)
        // Each is rounded to the cent before they are added, so the rows add up: 0.5 × 100.005 = 50.0025 and 0.0001 × 100.005 = 0.0100005.
        #expect(money("EUR").totalAmount(of: transaction(pricesAtTime: ["EUR": 100.005])) == 50.01)
    }

    @Test func aPaymentReceivedHasNoTotal() {
        let received = WalletTransaction(
            id: "rx", kind: .received, address: nil, date: .now, amountUSD: 50_000, status: .completed,
            chain: .init(amountBTC: 0.5, feeBTC: nil, feeUSD: nil, txid: "rx")
        )
        #expect(money("EUR").totalAmount(of: received) == nil)
    }
}

/// The review notes when the network fee is a large share of the total (what is sent and the fee).
@MainActor
struct FeeShareTests {
    private func quote(amountBTC: Decimal, feeBTC: Decimal) -> SendQuote {
        var quote = SendQuote(
            text: "", currency: .btc, fiat: Currency.named("USD"), fiatPerBTC: 100_000, balanceBTC: 10, feeBTC: feeBTC
        )
        quote.exactAmountBTC = amountBTC
        return quote
    }

    @Test func aSmallShareHasNoNote() {
        // A fee of 0.00002 on 0.001 sent is 2% of the total.
        let small = quote(amountBTC: Decimal(string: "0.001") ?? 0, feeBTC: Decimal(string: "0.00002") ?? 0)
        #expect(!small.feeIsLargeShare)
        #expect(small.feeSharePercent == 2)
    }

    @Test func aFeeOverATenthOfTheTotalGetsANoteWithItsPercent() {
        // A dollar of fee on four dollars sent: five dollars in all, a fifth of it.
        let large = quote(amountBTC: Decimal(string: "0.00004") ?? 0, feeBTC: Decimal(string: "0.00001") ?? 0)
        #expect(large.feeIsLargeShare)
        #expect(large.feeSharePercent == 20)
    }

    @Test func exactlyATenthHasNoNote() {
        // 0.00001 of 0.0001 in all.
        let tenth = quote(amountBTC: Decimal(string: "0.00009") ?? 0, feeBTC: Decimal(string: "0.00001") ?? 0)
        #expect(!tenth.feeIsLargeShare)
        #expect(tenth.feeSharePercent == 10)
    }

    @Test func nothingSentIsNoShare() {
        let nothing = quote(amountBTC: 0, feeBTC: Decimal(string: "0.00001") ?? 0)
        #expect(nothing.feeShare == 0)
        #expect(!nothing.feeIsLargeShare)
    }
}
