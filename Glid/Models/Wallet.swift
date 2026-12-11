//
//  Wallet.swift
//  Glid
//
//  Created by Lewis Webber on 26/10/2026.
//

import Foundation
import Observation

/// One of the user's wallets. Each has its own name, balance, transactions and theme, with the variant of it picked.
@Observable
final class Wallet: Identifiable, Decodable {
    let id: String
    /// The most characters a name may have, when it is given and when it is changed.
    static let maxNameLength = 20

    /// Changed by renaming the wallet in the wallet manager.
    var name: String
    /// The address money is received at: the first one that hasn't received anything yet, so it changes once it has been paid (a sync finds that,
    /// `LiveWalletRepository.apply`). Every earlier address keeps working.
    var address: String
    /// Changed by the theme switcher, together with `variant`.
    var theme: Theme
    /// Changed by the theme switcher, and saved with the wallet's record (`WalletRepository.saveAppearance`; the mock keeps it in
    /// memory only). One of the theme's variants.
    var variant: ThemeVariant
    var balanceUSD: Decimal
    var balanceBTC: Decimal
    /// This wallet's transactions, newest first.
    private(set) var transactions: [WalletTransaction]
    /// Whether what it shows (balance and transactions) comes from the network, or from a sync that did before. A wallet that
    /// was just imported has nothing yet, and shows zero until its first sync: that is not its balance, so it is not shown.
    /// Always true for a new wallet (nothing on the chain to find) and for the mock's.
    var hasSynced: Bool
    /// Set when it couldn't be synced (no connection) and its balance is shown anyway, as a note, with a message: nothing is known of
    /// it. Not kept: the next launch starts over.
    var showsBalanceBeforeSync = false
    /// When the wallet was last put in the iCloud backup (`ICloudBackupManager`). Nil when it never was, or the backup was turned off.
    var backupDate: Date?
    /// When the wallet was made or brought back on this phone, if that is known (a real wallet's record says; the mock's is made up).
    var createdAt: Date?
    /// When the wallet was last backed up to iCloud, in words for a row, or that it never was.
    var backupSummary: String {
        guard let backupDate else { return "Not backed up" }
        return "Last backup: \(backupDate.backupStamp)"
    }

    /// Whether the person is reminded to back the wallet up to iCloud when money arrives and it has no backup. Turned off by "Don't
    /// remind me again", for this wallet only.
    var remindsToBackUp = true
    /// When the reminder was last shown for this wallet, so it comes at most once a day (`backupReminderGap`).
    var lastBackupReminder: Date?
    /// Set when money has arrived that the screen hasn't yet had the chance to remind about, and cleared by `takeReceipt`. Whether it is
    /// still on its way (every payment that arrived is pending, not yet in a block) or is in, which the reminder says in its words.
    private(set) var hasUnseenReceipt = false
    private(set) var unseenReceiptIsPending = false
    /// When the money was first noticed, so a reminder that waited for the wallet to be on screen doesn't say it "just" arrived.
    private(set) var unseenReceiptSince: Date?

    /// The least time between two reminders for a wallet.
    static let backupReminderGap: TimeInterval = 24 * 60 * 60

    init(
        id: String,
        name: String,
        address: String,
        theme: Theme,
        variant: ThemeVariant,
        balanceUSD: Decimal,
        balanceBTC: Decimal,
        transactions: [WalletTransaction],
        hasSynced: Bool = true
    ) {
        self.id = id
        self.name = name
        self.address = address
        self.theme = theme
        self.variant = variant
        self.balanceUSD = balanceUSD
        self.balanceBTC = balanceBTC
        self.transactions = transactions.sorted { $0.date > $1.date }
        self.hasSynced = hasSynced
    }

    /// Replaces the whole history, as a sync finds it.
    func setTransactions(_ newTransactions: [WalletTransaction]) {
        // Money that has arrived since the last look. Not before the wallet's first sync: that finds its whole history, which didn't
        // just arrive.
        let known = Set(transactions.map(\.id))
        let arrived = newTransactions.filter { $0.kind == .received && !known.contains($0.id) }
        if hasSynced, !arrived.isEmpty {
            let isPending = arrived.allSatisfy { $0.status == .pending }
            unseenReceiptIsPending = hasUnseenReceipt ? unseenReceiptIsPending && isPending : isPending
            if !hasUnseenReceipt { unseenReceiptSince = .now }
            hasUnseenReceipt = true
        }
        transactions = newTransactions.sorted { $0.date > $1.date }
    }

    /// Whether money has arrived that the person should be reminded about: the wallet has no iCloud backup, they haven't asked not to be
    /// reminded, and it is a day since the last time. (Whether money has arrived is `hasUnseenReceipt`; the mock's wallets have a backup.)
    func isDueBackupReminder(at now: Date = .now) -> Bool {
        guard backupDate == nil, remindsToBackUp else { return false }
        guard let lastBackupReminder else { return true }
        return now.timeIntervalSince(lastBackupReminder) >= Self.backupReminderGap
    }

    /// Clears the note that money has arrived, once the screen has dealt with it (shown the reminder, or found there was none to show).
    func takeReceipt() {
        hasUnseenReceipt = false
        unseenReceiptSince = nil
    }

    /// Sets the price at the time on the transactions it is for, by transaction id.
    func setPricesAtTime(_ prices: [String: [String: Decimal]]) {
        transactions = transactions.map { transaction in
            guard let prices = prices[transaction.id] else { return transaction }
            var priced = transaction
            priced.pricesAtTime = prices
            return priced
        }
    }

    /// Puts a transaction in the history, in its place by date (a new one is the newest, so the first).
    func add(_ transaction: WalletTransaction) {
        let index = transactions.firstIndex { $0.date < transaction.date } ?? transactions.endIndex
        transactions.insert(transaction, at: index)
    }

    /// Whether this is a new wallet: one with nothing in it and no history, which shows a single Add money button
    /// instead of the actions and the transactions.
    ///
    /// For now a wallet counts as new when its balance is 0 and it has no transactions. That is only a stand-in for
    /// "this wallet was just created". It is also true of a wallet that was emptied but never had a transaction
    /// recorded (before the history has loaded, say), and false for a new wallet that has been sent a first
    /// transaction, which is right. When the real mechanism is built there is more to consider, e.g. a `isNew` flag
    /// saved with the wallet record when it is created or imported, cleared at its first transaction, and what an
    /// imported wallet whose history is still syncing should show.
    var isNew: Bool {
        // Not before the first sync: a wallet that holds money would look empty until it arrives.
        hasSynced && balanceBTC == 0 && balanceUSD == 0 && transactions.isEmpty
    }

    /// Whether there is anything to send. Send is disabled when not.
    ///
    /// For now that is any balance above 0. Later it should be a balance above the network fee, as a balance smaller
    /// than the fee can't be sent either, so the check will be on the spendable balance rather than on 0.
    var canSend: Bool {
        balanceBTC > 0
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, address, theme, variant, balanceUSD, balanceBTC, transactions
    }

    required convenience init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let theme = try container.decode(Theme.self, forKey: .theme)
        self.init(
            id: try container.decode(String.self, forKey: .id),
            name: try container.decode(String.self, forKey: .name),
            address: try container.decode(String.self, forKey: .address),
            theme: theme,
            variant: theme.variant(id: try container.decode(String.self, forKey: .variant)),
            balanceUSD: try container.decode(Decimal.self, forKey: .balanceUSD),
            balanceBTC: try container.decode(Decimal.self, forKey: .balanceBTC),
            transactions: try container.decode([WalletTransaction].self, forKey: .transactions)
        )
    }
}
