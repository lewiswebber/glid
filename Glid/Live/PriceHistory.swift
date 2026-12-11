//
//  PriceHistory.swift
//  Glid
//

import Foundation

/// The price of a bitcoin when each transaction happened, kept on the device by transaction id so it is fetched once, whatever the
/// service later says. A pending transaction is priced as it was first seen, and keeps that price when it confirms.
enum PriceHistory {
    /// How far back the history is priced: what the transactions card shows, "last 6 months". Older ones are shown at today's price.
    static var cutoff: Date {
        Calendar.current.date(byAdding: .month, value: -6, to: .now) ?? .distantPast
    }

    private static var saved: [String: [String: Double]] = (try? LiveStorage.readPriceHistory()) ?? [:]

    /// The prices saved for a transaction, by currency code, or nil if there are none yet.
    static func prices(for txid: String) -> [String: Decimal]? {
        saved[txid]?.mapValues { Decimal($0) }
    }

    /// Forgets the prices of these transactions, as the wallet they belong to is removed.
    static func remove(for txids: [String]) {
        guard txids.contains(where: { saved[$0] != nil }) else { return }
        for txid in txids { saved[txid] = nil }
        do {
            try LiveStorage.writePriceHistory(saved)
        } catch {
            #if DEBUG
            print("Couldn't save the price history: \(error)")
            #endif
        }
    }

    /// Saves `prices` for these transactions.
    static func save(_ prices: [String: Decimal], for txids: [String]) {
        guard !txids.isEmpty else { return }
        let stored = prices.mapValues { NSDecimalNumber(decimal: $0).doubleValue }
        for txid in txids { saved[txid] = stored }
        do {
            try LiveStorage.writePriceHistory(saved)
        } catch {
            // Still held for this launch: only being fetched again next time is lost.
            #if DEBUG
            print("Couldn't save the price history: \(error)")
            #endif
        }
    }
}
