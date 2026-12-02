//
//  WalletStore.swift
//  Glid
//
//  Created by Lewis Webber on 27/10/2026.
//

import Foundation
import Observation
import SwiftUI

/// Provides the user's wallets, each with its theme and transactions, in display order.
///
/// They come from the repository `DevSettings.dataSource` chooses: the mock, or the real wallets. This is the one place
/// that chooses, so nothing else needs to know which is in use.
@Observable
final class WalletStore {
    /// The wallets, loaded once. Views that start from them use this, so building a view doesn't load them again.
    static let shared = WalletStore(repository: DevSettings.dataSource.repository)

    /// The wallets in display order. A wallet made while the app runs is added at the end.
    private(set) var wallets: [Wallet]

    /// The price of a bitcoin in each supported currency, by code: the last ones fetched (or the mock's). Empty when there
    /// have never been any.
    private(set) var prices: [String: Decimal]

    /// The price of a bitcoin in dollars. It is 0 when there has never been one.
    var usdPerBTC: Decimal { prices["USD"] ?? 0 }

    /// The currency amounts are shown in, from the code that is kept: the person's choice, or dollars when there is no price in
    /// it (it was chosen before any were fetched, or by a version with others), so an amount is never shown in the wrong one.
    func displayCurrency(code: String) -> Currency {
        let currency = Currency.named(code)
        return price(in: currency) > 0 ? currency : Currency.named("USD")
    }

    /// The price of a bitcoin in `currency`. It is 0 when there is none.
    func price(in currency: Currency) -> Decimal {
        prices[currency.code] ?? 0
    }

    /// An amount in dollars (what wallets and transactions hold) as it reads in `currency`, at today's prices: the same bitcoin
    /// is worth the same in each. An amount in dollars stays as it is when there is no price to go by.
    func amount(fromUSD usd: Decimal, in currency: Currency) -> Decimal {
        guard currency.code != "USD", usdPerBTC > 0 else { return usd }
        let price = price(in: currency)
        return price > 0 ? usd * price / usdPerBTC : usd
    }

    /// The other way: an amount typed in `currency`, in dollars.
    func usd(from amount: Decimal, in currency: Currency) -> Decimal {
        guard currency.code != "USD", usdPerBTC > 0 else { return amount }
        let price = price(in: currency)
        return price > 0 ? amount * usdPerBTC / price : amount
    }

    @ObservationIgnored private let repository: WalletRepository

    init(repository: WalletRepository) {
        self.repository = repository
        wallets = repository.loadWallets()
        prices = repository.lastKnownPrices ?? [:]
    }

    /// Makes a wallet from a recovery phrase and adds it at the end. Returns it, or nil when this store makes no wallets
    /// (the mock).
    @discardableResult
    func addWallet(
        name: String,
        phrase: RecoveryPhrase,
        passphrase: String? = nil,
        scheme: AddressScheme = .bip84,
        isImported: Bool = false,
        appearance: WalletAppearance? = nil
    ) throws -> Wallet? {
        let wallet = try repository.addWallet(
            name: name, phrase: phrase, passphrase: passphrase, scheme: scheme, isImported: isImported, appearance: appearance
        )
        if let wallet {
            wallets.append(wallet)
        } else if wallets.isEmpty {
            // The mock makes no wallet: if its samples were all removed (to see what follows), they come back.
            wallets = repository.loadWallets()
        }
        beginSetup(of: wallet)
        return wallet
    }

    /// The wallets whose keys the phone still holds but that the app has no record of (see `WalletRepository.foundWallets`).
    func foundWallets() -> [FoundWallet] {
        repository.foundWallets()
    }

    /// Deletes a found wallet's keys for good (see `WalletRepository.deleteFoundWallet`).
    func removeFoundWallet(_ found: FoundWallet) throws {
        try repository.deleteFoundWallet(found)
    }

    /// Notes that the wallet's iCloud backup was deleted: it is "Not backed up" again, and its reminder can come back.
    func forgetBackup(of wallet: Wallet) {
        wallet.backupDate = nil
        wallet.backupRecordID = nil
        wallet.backupAppearanceIsStale = false
        repository.saveBackup(of: wallet)
    }

    /// Brings the wallets found back (see `WalletRepository.restoreFoundWallets`), the first of them being the one the screen waits for.
    /// The mock makes none, and its first wallet stands in.
    func restoreFoundWallets(_ found: [FoundWallet]) throws {
        let restored = try repository.restoreFoundWallets(found)
        wallets.append(contentsOf: restored)
        if restored.isEmpty, wallets.isEmpty { wallets = repository.loadWallets() }
        beginSetup(of: restored.first)
    }

    /// The new wallet's first sync starts at once, and the screen it opens on waits for it (`setup`). The mock makes no wallet: its first
    /// one stands in, with a made-up wait.
    private func beginSetup(of wallet: Wallet?) {
        guard let settingUp = wallet ?? wallets.first else { return }
        setup = WalletSetup(walletID: settingUp.id, progress: LoadingProgress(step: setupProgressStep))
        Task { await refresh() }
    }

    /// A wallet that has just been made, while its first sync is under way: what the loading screen on its home shows.
    struct WalletSetup {
        let walletID: String
        let progress: LoadingProgress
    }

    /// The wallet being set up, or nil when none is. Set when a wallet is made, and cleared by `endSetup` once the screen has shown
    /// it done.
    private(set) var setup: WalletSetup?

    /// Takes the loading screen away, once the home has shown the setup at 100%.
    func endSetup() {
        setup = nil
    }

    /// Whether a wallet that a refresh looks at hasn't been synced yet, and so doesn't know what it holds. (One that isn't on screen waits
    /// until it is: see `walletsToRefresh`.)
    var hasUnsyncedWallets: Bool {
        walletsToRefresh().contains { !$0.hasSynced }
    }

    /// Looks for where an imported phrase's money is. See `WalletRepository.findMatch`. `progress` is told how much is done.
    func findMatch(
        for phrase: RecoveryPhrase,
        passphrase: String?,
        knownScheme: AddressScheme? = nil,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> ImportMatch {
        try await repository.findMatch(for: phrase, passphrase: passphrase, knownScheme: knownScheme, progress: progress)
    }

    /// Builds a payment from `wallet`, for the review. See `WalletRepository.prepareSend`.
    func prepareSend(from wallet: Wallet, to address: String, amountBTC: Decimal?) async throws -> SendPreview? {
        try await repository.prepareSend(from: wallet, to: address, amountBTC: amountBTC, speed: DevSettings.feeSpeed)
    }

    /// What a payment from `wallet` would cost in fees now. See `WalletRepository.feeEstimator`.
    func feeEstimator(for wallet: Wallet) async -> FeeEstimator? {
        await repository.feeEstimator(for: wallet, speed: DevSettings.feeSpeed)
    }

    /// Sends a payment built by `prepareSend`. The wallet doesn't show it yet: see `showLatest`.
    func send(_ preview: SendPreview, from wallet: Wallet) async throws {
        try await repository.send(preview, from: wallet)
    }

    /// Saves the wallet's name after it was renamed. See `WalletRepository.saveName`.
    func saveName(of wallet: Wallet) {
        repository.saveName(of: wallet)
        // A wallet with an iCloud backup has its name kept there too, which the restore list shows: told now or when it can be.
        markBackupDetailsStale(of: wallet)
    }

    /// The wallet's recovery phrase and passphrase, read when asked and not kept here. Only to be called once the person has been
    /// approved (`AppLock.authorize`). See `WalletRepository.recoverySecret`.
    func recoverySecret(of wallet: Wallet) -> RecoverySecret? {
        repository.recoverySecret(of: wallet)
    }

    /// Notes that the wallet now has this iCloud backup (its date, and the record so a newer one can take its place), and keeps it.
    func recordBackup(_ backup: ICloudBackup, for wallet: Wallet) {
        wallet.backupDate = backup.date
        wallet.backupRecordID = backup.id
        // The backup was made with the wallet's look as it is.
        wallet.backupAppearanceIsStale = false
        repository.saveBackup(of: wallet)
    }

    /// Removes the wallet from this device (see `WalletRepository.removeWallet`). Throws when that can't be done, with it still here.
    func removeWallet(_ wallet: Wallet) throws {
        try repository.removeWallet(wallet)
        wallets.removeAll { $0.id == wallet.id }
        refreshedAt[wallet.id] = nil
        if setup?.walletID == wallet.id { setup = nil }
        if focusedWalletID == wallet.id { focusedWalletID = nil }
    }

    /// Keeps whether the wallet reminds about a backup, and when it last did.
    func saveBackupReminder(of wallet: Wallet) {
        repository.saveBackupReminder(of: wallet)
    }

    /// Puts the wallets in a new order, which is kept for the next launch.
    func reorder(_ reordered: [Wallet]) {
        wallets = reordered
        repository.saveOrder(of: reordered)
    }

    /// Saves the wallet's theme and variant, so they are the same next time the app opens. See `WalletRepository.saveAppearance`.
    func saveAppearance(of wallet: Wallet) {
        repository.saveAppearance(of: wallet)
        // A wallet with an iCloud backup has the look of it kept there too: it is told, now or when it can be.
        markBackupDetailsStale(of: wallet)
    }

    /// Notes that the wallet's backup has to be told its new name or look, and tries at once. The flag keeps the old name from when it was
    /// only the look (`backupAppearanceIsStale`): it now means either.
    private func markBackupDetailsStale(of wallet: Wallet) {
        guard wallet.backupRecordID != nil else { return }
        wallet.backupAppearanceIsStale = true
        repository.saveBackup(of: wallet)
        Task { await syncBackupDetails() }
    }

    /// Tells the iCloud backups of the wallets whose name, theme or variant has changed since, which is tried again at each refresh until
    /// it has been done. Nothing is said to the person: a backup with an old name or look only restores a wallet that has the older. With
    /// no connection it waits.
    func syncBackupDetails() async {
        if DevSettings.dataSource == .live, NetworkMonitor.shared.isOffline { return }
        for wallet in wallets { await syncBackupDetails(of: wallet, in: ICloudBackups.store) }
    }

    /// Tells `store` the wallet's name and look, if its backup hasn't been told. Whatever goes wrong leaves it to be done again later; a
    /// name or look that changed while it was being told is told again.
    func syncBackupDetails(of wallet: Wallet, in store: ICloudBackupStore) async {
        guard wallet.backupAppearanceIsStale, let id = wallet.backupRecordID else { return }
        let name = wallet.name
        let appearance = WalletAppearance(of: wallet)
        do {
            try await store.updateDetails(id: id, walletName: name, appearance: appearance)
        } catch {
            return
        }
        guard wallet.name == name, WalletAppearance(of: wallet) == appearance else {
            return await syncBackupDetails(of: wallet, in: store)
        }
        wallet.backupAppearanceIsStale = false
        repository.saveBackup(of: wallet)
    }

    /// Shows what is known of the wallet now, a payment just sent included. Called inside an animation, the new row slides in.
    func showLatest(of wallet: Wallet) {
        repository.update(wallet, usdPerBTC: usdPerBTC)
    }

    /// `showLatest` for every wallet: what a refresh found, which it leaves for the screen to bring in.
    func showLatestOfAll() {
        for wallet in wallets { showLatest(of: wallet) }
    }

    /// The refresh that is under way, if any, so a second request joins it instead of repeating its requests.
    @ObservationIgnored private var running: Task<Void, Never>?

    /// The wallet on screen, set by the screen (`focus(on:)`). A refresh looks at this one: every wallet at every refresh was more requests
    /// than the public servers allow (700 an hour from one address), and the others are brought up to date when they come on screen. Nil
    /// until the screen has said, when every wallet is refreshed.
    @ObservationIgnored private(set) var focusedWalletID: String?
    @ObservationIgnored private var refreshedAt: [String: Date] = [:]
    /// How long a wallet's last refresh counts as recent enough that it isn't looked at again when it comes on screen.
    private let freshFor: TimeInterval = 60

    /// The wallets a refresh looks at: the one on screen and the one being set up. A wallet that has never been synced waits until it is on
    /// screen, as its first scan is dozens of requests (ten wallets brought back at once were a limit's worth), and shows a note in place of its balance meanwhile.
    func walletsToRefresh() -> [Wallet] {
        let settingUp = setup?.walletID
        // Before the screen has said which is shown, and with nothing being set up: every wallet. Wallets brought back start their setup
        // before any is on screen, and it is the first of them that is looked at.
        guard focusedWalletID != nil || settingUp != nil else { return wallets }
        return wallets.filter { $0.id == focusedWalletID || $0.id == settingUp }
    }

    /// Says which wallet is on screen. One that comes on screen by a swipe, and whose last refresh is not recent (or that was never synced),
    /// is brought up to date quietly, so what it shows is not stale. The first wallet shown is the entrance's to refresh.
    func focus(on id: String?) {
        let previous = focusedWalletID
        focusedWalletID = id
        guard previous != nil, let id, id != previous, DevSettings.dataSource == .live,
              running == nil, setup == nil, let wallet = wallets.first(where: { $0.id == id }) else { return }
        if let last = refreshedAt[id], Date().timeIntervalSince(last) < freshFor { return }
        Task { await refreshQuietly(wallet) }
    }

    /// Refreshes one wallet with nothing said and nothing shown moving but its numbers: a failure leaves what it had.
    private func refreshQuietly(_ wallet: Wallet) async {
        guard !NetworkMonitor.shared.isOffline else { return }
        do {
            try await repository.refresh(wallet, usdPerBTC: usdPerBTC, progress: nil)
            refreshedAt[wallet.id] = .now
            withAnimation(.smooth) { showLatest(of: wallet) }
        } catch {
            #if DEBUG
            print("Couldn't refresh \(wallet.name): \(error)")
            #endif
        }
    }

    /// Brings the wallets up to date from the network, all at once (`walletsToRefresh`: the one on screen, and any not yet synced). A
    /// wallet that can't be reached keeps what it had, and the others are still refreshed. Called while a refresh is already under way, it
    /// waits for that one.
    func refresh() async {
        if let running {
            await running.value
            return
        }
        let task = Task { await refreshAll() }
        running = task
        await task.value
        running = nil
        // Online again, or just refreshed: a good time to tell a backup of a wallet's new name or look.
        Task { await syncBackupDetails() }
    }

    /// The part of a wallet's setup that fetching the prices is, ahead of its first sync.
    private let pricesShareOfSetup = 0.1

    /// The setup's percentage moves in jumps of this much, though the sync reports far more finely, so the digits can roll.
    private let setupProgressStep = 0.1

    /// True when the last refresh was given up on waiting for (`refresh(waitingAtMost:)`): a server is slow to answer, which is not the
    /// same as there being no connection, or a server saying no. It carries on in the background and the wallets update when it is done.
    private(set) var lastRefreshWasSlow = false

    /// True when the last refresh couldn't bring a wallet up to date (a server wouldn't answer): the wallet keeps what it had.
    private(set) var lastRefreshFailed = false

    private func refreshAll() async {
        lastRefreshFailed = false
        // The prices first, as the amounts in dollars come from them. Without them the last ones are kept.
        if let fetched = try? await repository.fetchPrices() { prices = fetched }
        let price = usdPerBTC
        // Only the wallet being set up reports its progress: the rest are quick, and nobody is watching them.
        let setup = setup
        setup?.progress.report(pricesShareOfSetup)
        await withTaskGroup(of: Void.self) { group in
            for wallet in walletsToRefresh() {
                let progress = setupReporter(for: wallet, in: setup)
                group.addTask { @MainActor [repository] in
                    do {
                        try await repository.refresh(wallet, usdPerBTC: price, progress: progress)
                        self.refreshedAt[wallet.id] = .now
                        if progress != nil { setup?.progress.report(1) }
                    } catch {
                        // It keeps its last known balance and history, and `lastRefreshFailed` lets the screen say so.
                        self.lastRefreshFailed = true
                        #if DEBUG
                        print("Couldn't refresh \(wallet.name): \(error)")
                        #endif
                    }
                }
            }
        }
    }

    /// What a wallet's first sync tells how far it has got, if it is the wallet being set up: after the prices, which are the first
    /// part of the bar.
    private func setupReporter(for wallet: Wallet, in setup: WalletSetup?) -> (@Sendable (Double) -> Void)? {
        guard let setup, setup.walletID == wallet.id else { return nil }
        let report = setup.progress.reporter
        let pricesShare = pricesShareOfSetup
        return { fraction in report(pricesShare + (1 - pricesShare) * fraction) }
    }

    /// `refresh()`, but not waiting for it longer than `limit`: it carries on in the background and the wallets update when it
    /// is done, its new transactions sliding in then. Done in time, they are left to the caller (`showLatestOfAll`), to bring in
    /// once its own animations have settled. (A task group can't do this: it waits for all its children, the slow one too.)
    func refresh(waitingAtMost limit: Duration) async {
        lastRefreshWasSlow = false
        await withCheckedContinuation { continuation in
            let first = FirstCaller()
            Task {
                await refresh()
                if first.claim() {
                    continuation.resume()
                } else {
                    withAnimation(.smooth) { showLatestOfAll() }
                }
            }
            Task {
                try? await Task.sleep(for: limit)
                if first.claim() {
                    lastRefreshWasSlow = true
                    continuation.resume()
                }
            }
        }
    }
}

extension DevSettings.DataSource {
    fileprivate var repository: WalletRepository {
        switch self {
        case .mock: MockWalletRepository()
        case .live: LiveWalletRepository()
        }
    }
}
