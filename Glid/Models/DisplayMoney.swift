//
//  DisplayMoney.swift
//  Glid
//

import Foundation

/// Shows the dollar amounts that wallets and transactions hold in the currency the person chose (`Currency.storageKey`), at
/// today's prices. A view keeps the stored code with `@AppStorage` and builds one from it, so it redraws when the choice or the
/// prices change.
struct DisplayMoney {
    /// The currency amounts are shown in: the chosen one, or dollars when there is no price in it yet.
    let currency: Currency
    private let store: WalletStore

    init(code: String, store: WalletStore = .shared) {
        self.store = store
        currency = store.displayCurrency(code: code)
    }

    /// An amount in dollars, as it reads in the currency.
    func amount(_ usd: Decimal) -> Decimal {
        store.amount(fromUSD: usd, in: currency)
    }

    /// What a transaction was worth when it happened, in the currency, when its price at the time is known. Otherwise its
    /// amount at today's prices.
    func amount(of transaction: WalletTransaction) -> Decimal {
        if let btc = transaction.chain?.amountBTC, let price = transaction.pricesAtTime?[currency.code] {
            return btc * price
        }
        return amount(transaction.amountUSD)
    }

    /// What the network fee of a transaction was worth when it happened, as `amount(of:)`. Nil if it paid none.
    func feeAmount(of transaction: WalletTransaction) -> Decimal? {
        if let btc = transaction.chain?.feeBTC, let price = transaction.pricesAtTime?[currency.code] {
            return btc * price
        }
        return transaction.feeUSD.map(amount)
    }

    /// What left the wallet for a payment sent: its amount and its fee, each rounded as it is shown so the rows add up to it. Nil if
    /// it paid no fee (a payment received).
    func totalAmount(of transaction: WalletTransaction) -> Decimal? {
        guard let fee = feeAmount(of: transaction) else { return nil }
        let places = currency.fractionDigits
        return SendQuote.rounded(amount(of: transaction), places: places) + SendQuote.rounded(fee, places: places)
    }

    func format(of transaction: WalletTransaction) -> String {
        currency.format(amount(of: transaction))
    }

    /// An amount in dollars written in the currency, e.g. "€11,692.80".
    func format(_ usd: Decimal) -> String {
        currency.format(amount(usd))
    }

    /// An amount in dollars as the whole units of the currency and what is left in its decimals (cents), rounded once to the
    /// nearest, so 12708.996 gives (12709, 0) rather than (12708, 0). For the yen there are no decimals, so it is always 0.
    func wholeAndFraction(_ usd: Decimal) -> (whole: Int, fraction: Int) {
        let scale = Decimal(sign: .plus, exponent: currency.fractionDigits, significand: 1)
        var scaled = amount(usd) * scale
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        let units = NSDecimalNumber(decimal: rounded).intValue
        let divisor = NSDecimalNumber(decimal: scale).intValue
        return (units / divisor, units % divisor)
    }
}
