//
//  WalletNameBank.swift
//  Glid
//

import Foundation

/// Names to show as an example in the name field of a new wallet ("e.g. Personal"). The first not already used by one of
/// the wallets is the one shown, so a second wallet gets "e.g. Business" when "Personal" is taken.
enum WalletNameBank {
    static let names = [
        "Personal", "Business", "Savings", "Spending", "Travel", "Family",
        "Investing", "Emergency", "Gifts", "Holiday", "Long term", "Side project"
    ]

    /// The name to show: the first name in the bank that isn't in `existing`, ignoring case. With the whole bank used, "Wallet 2",
    /// "Wallet 3" and so on, whichever is free.
    static func suggestion(excluding existing: [String]) -> String {
        let taken = Set(existing.map { $0.trimmingCharacters(in: .whitespaces).lowercased() })
        if let name = names.first(where: { !taken.contains($0.lowercased()) }) {
            return name
        }
        var number = existing.count + 1
        while taken.contains("wallet \(number)") { number += 1 }
        return "Wallet \(number)"
    }
}
