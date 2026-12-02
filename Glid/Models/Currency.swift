//
//  Currency.swift
//  Glid
//

import Foundation

/// A currency the balances can be shown in, with the country whose flag stands for it.
nonisolated struct Currency: Identifiable, Hashable {
    /// The ISO 4217 code, e.g. "AUD".
    let code: String
    /// The two-letter code of the flag's country ("au"), which is the end of the flag's name in the asset catalog
    /// (`flag_au`). The euro has the European Union's.
    let countryCode: String

    var id: String { code }

    /// The name in English, e.g. "Australian Dollar".
    var name: String {
        Locale.enUS.localizedString(forCurrencyCode: code) ?? code
    }

    /// Where the display currency is kept, as its code.
    static let storageKey = "displayCurrency"
    static let defaultCode = "USD"

    /// The most used currencies, listed first. All of them are supported.
    static let popularCodes = ["USD", "EUR", "GBP", "JPY", "AUD"]

    /// The currencies a price can be had in, which are the ones mempool.space gives (`PriceService`). The others are kept in
    /// `all`, with their flags, for when another source of prices is added, but aren't offered: a balance can't be shown in
    /// them. Add a code here only once `PriceService` returns a price for it.
    static let supportedCodes: Set<String> = ["USD", "EUR", "GBP", "CAD", "CHF", "AUD", "JPY"]

    /// Whether balances can be shown in this currency.
    var isSupported: Bool { Self.supportedCodes.contains(code) }

    /// The currency for a stored code. One that isn't supported (a code kept from before, or from a later version) is the default.
    static func named(_ code: String) -> Currency {
        supported.first { $0.code == code } ?? Currency(code: defaultCode, countryCode: "us")
    }

    /// Every currency there is a flag for, by code, supported or not.
    static let all: [Currency] = flags
        .map { Currency(code: $0.key, countryCode: $0.value) }
        .sorted { $0.code < $1.code }

    /// The currencies that can be chosen.
    static let supported: [Currency] = all.filter(\.isSupported)

    static var popular: [Currency] { popularCodes.map(named) }

    /// How many decimals the currency is shown with: cents, or none for the yen.
    var fractionDigits: Int { code == "JPY" ? 0 : 2 }

    /// The currency's sign as it is written in English, e.g. "$", "€", "A$".
    var symbol: String {
        let formatter = NumberFormatter()
        formatter.locale = .enUS
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        return formatter.currencySymbol ?? code
    }

    /// An amount in this currency, e.g. "$12,708.48" or "¥1,950,000".
    func format(_ amount: Decimal) -> String {
        amount.formatted(.currency(code: code).locale(.enUS).precision(.fractionLength(fractionDigits)))
    }

    /// The flags are those of github.com/HatScripts/circle-flags (MIT), in `Assets.xcassets/Flags`, with the mask taken out
    /// (`CurrencyFlag` crops them). Only those a currency uses are in the app.
    private static let flags: [String: String] = [
        "AED": "ae",
        "AFN": "af",
        "ALL": "al",
        "AMD": "am",
        "ANG": "cw",
        "AOA": "ao",
        "ARS": "ar",
        "AUD": "au",
        "AWG": "aw",
        "AZN": "az",
        "BAM": "ba",
        "BBD": "bb",
        "BDT": "bd",
        "BGN": "bg",
        "BHD": "bh",
        "BIF": "bi",
        "BMD": "bm",
        "BND": "bn",
        "BOB": "bo",
        "BRL": "br",
        "BSD": "bs",
        "BTN": "bt",
        "BWP": "bw",
        "BYN": "by",
        "BZD": "bz",
        "CAD": "ca",
        "CDF": "cd",
        "CHF": "ch",
        "CLP": "cl",
        "CNY": "cn",
        "COP": "co",
        "CRC": "cr",
        "CUP": "cu",
        "CVE": "cv",
        "CZK": "cz",
        "DJF": "dj",
        "DKK": "dk",
        "DOP": "do",
        "DZD": "dz",
        "EGP": "eg",
        "ERN": "er",
        "ETB": "et",
        "EUR": "eu",
        "FJD": "fj",
        "FKP": "fk",
        "GBP": "gb",
        "GEL": "ge",
        "GHS": "gh",
        "GIP": "gi",
        "GMD": "gm",
        "GNF": "gn",
        "GTQ": "gt",
        "GYD": "gy",
        "HKD": "hk",
        "HNL": "hn",
        "HTG": "ht",
        "HUF": "hu",
        "IDR": "id",
        "ILS": "il",
        "INR": "in",
        "IQD": "iq",
        "IRR": "ir",
        "ISK": "is",
        "JMD": "jm",
        "JOD": "jo",
        "JPY": "jp",
        "KES": "ke",
        "KGS": "kg",
        "KHR": "kh",
        "KMF": "km",
        "KPW": "kp",
        "KRW": "kr",
        "KWD": "kw",
        "KYD": "ky",
        "KZT": "kz",
        "LAK": "la",
        "LBP": "lb",
        "LKR": "lk",
        "LRD": "lr",
        "LSL": "ls",
        "LYD": "ly",
        "MAD": "ma",
        "MDL": "md",
        "MGA": "mg",
        "MKD": "mk",
        "MMK": "mm",
        "MNT": "mn",
        "MOP": "mo",
        "MRU": "mr",
        "MUR": "mu",
        "MVR": "mv",
        "MWK": "mw",
        "MXN": "mx",
        "MYR": "my",
        "MZN": "mz",
        "NAD": "na",
        "NGN": "ng",
        "NIO": "ni",
        "NOK": "no",
        "NPR": "np",
        "NZD": "nz",
        "OMR": "om",
        "PAB": "pa",
        "PEN": "pe",
        "PGK": "pg",
        "PHP": "ph",
        "PKR": "pk",
        "PLN": "pl",
        "PYG": "py",
        "QAR": "qa",
        "RON": "ro",
        "RSD": "rs",
        "RUB": "ru",
        "RWF": "rw",
        "SAR": "sa",
        "SBD": "sb",
        "SCR": "sc",
        "SDG": "sd",
        "SEK": "se",
        "SGD": "sg",
        "SHP": "sh",
        "SLE": "sl",
        "SOS": "so",
        "SRD": "sr",
        "SSP": "ss",
        "STN": "st",
        "SYP": "sy",
        "SZL": "sz",
        "THB": "th",
        "TJS": "tj",
        "TMT": "tm",
        "TND": "tn",
        "TOP": "to",
        "TRY": "tr",
        "TTD": "tt",
        "TWD": "tw",
        "TZS": "tz",
        "UAH": "ua",
        "UGX": "ug",
        "USD": "us",
        "UYU": "uy",
        "UZS": "uz",
        "VES": "ve",
        "VND": "vn",
        "VUV": "vu",
        "WST": "ws",
        "XPF": "pf",
        "YER": "ye",
        "ZAR": "za",
        "ZMW": "zm"
    ]
}
