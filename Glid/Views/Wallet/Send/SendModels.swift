//
//  SendModels.swift
//  Glid
//

import Foundation

/// The screens of the send flow. All but `result` are numbered steps; the result screen takes the last number.
enum SendStep: Int, Comparable {
    case address
    /// The list of contacts to choose the address from, which goes back to the address.
    case contacts
    /// The name of the contact the address is being saved as, asked for when "Save to contacts" is ticked, before the amount.
    case name
    case amount
    case review
    /// The payment being signed and sent, which becomes the confirmation in the same screen.
    case result

    /// How many numbered steps there are: one more when the address is saved as a contact, which asks for its name.
    static func count(savesContact: Bool) -> Int { savesContact ? 4 : 3 }

    func number(savesContact: Bool) -> Int {
        switch self {
        case .address, .contacts: 1
        case .name: 2
        case .amount: savesContact ? 3 : 2
        case .review, .result: savesContact ? 4 : 3
        }
    }

    static func < (lhs: SendStep, rhs: SendStep) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// What the amount is typed in: the display currency, or bitcoin.
enum SendCurrency {
    case fiat
    case btc
}

/// The amount typed on the keypad, worked out in bitcoin and in the display currency `fiat` with the fee and the total, for a
/// wallet that has `balanceBTC` and whose price in `fiat` is `fiatPerBTC`.
/// The price and the fee are the real ones with real wallets, and mocks with the mock data.
struct SendQuote: Equatable {
    let text: String
    let currency: SendCurrency
    let fiat: Currency
    let fiatPerBTC: Decimal
    let balanceBTC: Decimal
    /// What the payment pays the network: an estimate while the amount is typed, the real fee once the payment is built.
    var feeBTC: Decimal = SendQuote.networkFeeBTC
    /// The amount in bitcoin when it is known exactly (Max, or a built payment), instead of worked out from the typed text.
    var exactAmountBTC: Decimal?

    /// A placeholder for the price of a bitcoin in dollars, until there is a real one.
    static let mockUSDPerBTC: Decimal = 100_000

    /// The mock's prices, in each supported currency: made up, near the real rates.
    static let mockPrices: [String: Decimal] = [
        "USD": mockUSDPerBTC,
        "EUR": 92_000,
        "GBP": 79_000,
        "CAD": 140_000,
        "CHF": 88_000,
        "AUD": 154_000,
        "JPY": 15_500_000
    ]

    /// The mock's network fee.
    static let networkFeeBTC = Decimal(string: "0.00002") ?? 0

    private var entered: Decimal { Decimal(string: text) ?? 0 }

    var amountBTC: Decimal {
        if let exactAmountBTC { return exactAmountBTC }
        guard currency == .fiat else { return entered }
        return fiatPerBTC > 0 ? Self.rounded(entered / fiatPerBTC, places: 8) : 0
    }

    var amountFiat: Decimal {
        if exactAmountBTC != nil { return Self.rounded(amountBTC * fiatPerBTC, places: fiat.fractionDigits) }
        return currency == .fiat ? entered : Self.rounded(entered * fiatPerBTC, places: fiat.fractionDigits)
    }

    var feeFiat: Decimal { Self.rounded(feeBTC * fiatPerBTC, places: fiat.fractionDigits) }
    var totalBTC: Decimal { amountBTC + feeBTC }
    var totalFiat: Decimal { amountFiat + feeFiat }

    /// The most decimals that can be typed: cents (none for the yen), or satoshis.
    var maxDecimals: Int { currency == .fiat ? fiat.fractionDigits : 8 }

    /// A fee over this share of the total (what is sent and the fee) is noted on the review: a dollar of fee on a payment of four is a fifth.
    static let largeFeeShare = Decimal(string: "0.1") ?? 0

    /// The fee as a share of the total on the review (0.2 is a fifth), which is what the person can check against the Total row. Zero when
    /// nothing is sent.
    var feeShare: Decimal { amountBTC > 0 ? feeBTC / totalBTC : 0 }
    var feeIsLargeShare: Bool { feeShare > Self.largeFeeShare }
    /// `feeShare` as a whole percent, for the words.
    var feeSharePercent: Int { NSDecimalNumber(decimal: Self.rounded(feeShare * 100, places: 0)).intValue }

    /// Whether the amount and the fee together are more than the wallet holds.
    var exceedsBalance: Bool { totalBTC > balanceBTC }
    /// What the wallet holds, in the currency being typed, for the header.
    var balanceTitle: StepTitle {
        let amount = currency == .fiat
            ? fiat.format(Self.rounded(balanceBTC * fiatPerBTC, places: fiat.fractionDigits))
            : "\(balanceBTC.formatted(.number.locale(.enUS).precision(.fractionLength(0...8)))) BTC"
        return StepTitle(prefix: "BALANCE: ", value: amount)
    }
    var canReview: Bool { amountBTC > 0 && !exceedsBalance }

    static func rounded(_ value: Decimal, places: Int, mode: NSDecimalNumber.RoundingMode = .plain) -> Decimal {
        var value = value
        var result = Decimal()
        NSDecimalRound(&result, &value, places, mode)
        return result
    }

    /// `text` with a key typed on the keypad: a digit or ".". Keys that make no sense (a second ".", more decimals
    /// than the currency has, a very long number) are ignored, and a leading zero gives way to the next digit.
    func typing(_ key: String) -> String {
        let maxWholeDigits = 9
        if key == "." {
            // A currency without decimals has no point to type.
            if maxDecimals == 0 { return text }
            return text.contains(".") ? text : (text.isEmpty ? "0." : text + ".")
        }
        if let dot = text.firstIndex(of: ".") {
            let decimals = text.distance(from: dot, to: text.endIndex) - 1
            return decimals < maxDecimals ? text + key : text
        }
        if text == "0" { return key == "0" ? text : key }
        return text.count < maxWholeDigits ? text + key : text
    }

    /// `text` as the amount reads: grouped, e.g. "1,250.5". Empty reads as zero. The currency's sign is drawn separately.
    static func display(_ text: String) -> String {
        let parts = text.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let whole = parts.first.map(String.init) ?? ""
        let groupedWhole = (Decimal(string: whole) ?? 0).formatted(.number.locale(.enUS).grouping(.automatic))
        var result = groupedWhole
        if text.contains(".") {
            result += "." + (parts.count > 1 ? String(parts[1]) : "")
        }
        return result
    }
}
