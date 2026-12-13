//
//  WalletRepository.swift
//  Glid
//

import Foundation

/// A payment built and ready to be sent, as the review shows it. `prepared` is what a real wallet signs and sends, and is
/// nil for the mock's.
struct SendPreview {
    let address: String
    let amountBTC: Decimal
    let feeBTC: Decimal
    fileprivate(set) var prepared: PreparedSend?
}

/// Where the user's wallets come from. `WalletStore` picks the one in use from `DevSettings.dataSource`.
protocol WalletRepository {
    /// The wallets in display order. Empty when there are none, or when they couldn't be loaded.
    func loadWallets() -> [Wallet]

    /// Makes a wallet from a recovery phrase (a new one, or one being imported) and saves it. Returns it, or nil when
    /// this repository makes no wallets (the mock). `scheme` is how its addresses are derived (see `findMatch`). An imported
    /// wallet may hold money that hasn't been fetched yet, and a new one is known to be empty. `id` is the wallet's id when it is known
    /// beforehand: one brought back from the iCloud backup keeps the id it has there, so the backup finds it again.
    func addWallet(
        name: String,
        phrase: RecoveryPhrase,
        passphrase: String?,
        scheme: AddressScheme,
        isImported: Bool,
        appearance: WalletAppearance?,
        id: String?
    ) throws -> Wallet?

    /// For a phrase to import: looks for where its money is, on the network, and returns how its addresses are derived. Throws
    /// an `ImportError`: the phrase is invalid, the network can't be reached, or the wallet is one already here (which is told before
    /// the network is asked). `progress` is told how much is done, 0 to 1, in jumps (the mock's are made up). When the address type is
    /// known (`knownScheme`: a backup kept it) there is nothing to look for: the answer comes at once, with no network.
    func findMatch(
        for phrase: RecoveryPhrase,
        passphrase: String?,
        knownScheme: AddressScheme?,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> ImportMatch

    /// The price of a bitcoin now in each supported currency, by code, or nil when this repository has no real ones (the mock).
    /// Throws when the prices can't be fetched.
    func fetchPrices() async throws -> [String: Decimal]?

    /// The last prices fetched, to show before there are new ones, or nil if there are none. (The mock's are made up.)
    var lastKnownPrices: [String: Decimal]? { get }

    /// Brings a wallet's balance up to date from the network, in dollars at `usdPerBTC`. Its transactions are only set the
    /// first time (`hasSynced` false): after that, what is new is shown by `update`, so the screen can animate it in. Throws
    /// when the network can't be reached. `progress`, when there is one, is told how much of a first sync is done, 0 to 1, in many
    /// small steps; with one the mock makes the wait up, which it doesn't without.
    func refresh(_ wallet: Wallet, usdPerBTC: Decimal, progress: (@Sendable (Double) -> Void)?) async throws

    /// Works out what a payment from `wallet` would cost in network fees now, from the fee `speed` asks and the coins the wallet would
    /// spend, for the amount step before a payment is built. Nil when this repository has no real estimate (the mock), or the rates
    /// can't be fetched.
    func feeEstimator(for wallet: Wallet, speed: FeeSpeed) async -> FeeEstimator?

    /// Whether `address` is one of `wallet`'s own, an earlier receiving address included. Worked out on the phone. The mock knows only
    /// the wallet's one address.
    func ownsAddress(_ address: String, wallet: Wallet) -> Bool

    /// Builds a payment from `wallet` of `amountBTC` to `address` (everything it can spend when nil, less the fee), at the fee
    /// `speed` asks. Nothing is sent yet. Nil for a repository that sends nothing (the mock). Throws a `SendError`.
    func prepareSend(from wallet: Wallet, to address: String, amountBTC: Decimal?, speed: FeeSpeed) async throws -> SendPreview?

    /// Signs and sends a prepared payment. Throws a `SendError`. The wallet's own balance and transactions are left as they were:
    /// the payment is shown by `update`, when the screen is ready for it to slide in. `prices` are the prices of a bitcoin the person saw
    /// while typing and reviewing: the payment is kept at them, so its history reads what was typed, not an hourly price.
    func send(_ preview: SendPreview, from wallet: Wallet, prices: [String: Decimal]) async throws

    /// Sets what is known about the wallet (its balance and transactions, as last synced, in dollars at `usdPerBTC`) on it, without
    /// asking the network.
    func update(_ wallet: Wallet, usdPerBTC: Decimal)

    /// Saves the wallet's theme and variant (by their ids), so they are kept between launches. The mock keeps its edits in
    /// memory only.
    func saveAppearance(of wallet: Wallet)

    /// Saves the wallet's name, so it is kept between launches.
    func saveName(of wallet: Wallet)

    /// Saves the order the wallets are in, so they come back in it.
    func saveOrder(of wallets: [Wallet])

    /// The wallet's recovery phrase and passphrase, to show to the person or to back up: read from where the keys are kept, so only
    /// after they have been approved (`AppLock.authorize`), and not kept by the caller longer than it is needed. Nil when it can't be
    /// read. The mock's is the design's placeholder.
    func recoverySecret(of wallet: Wallet) -> RecoverySecret?

    /// Saves when the wallet was last put in the iCloud backup (`Wallet.backupDate`), so it is kept between launches.
    func saveBackup(of wallet: Wallet)

    /// The wallets whose keys this device holds but that have no record: what a fresh install finds, as keys in the Keychain outlive the app.
    /// Empty when there are none. The mock's are made up (`DevSettings.mockFoundWallets`).
    func foundWallets() -> [FoundWallet]

    /// Brings the wallets `found` back: their records are made again (from the copy kept with their keys, or from what the keys say), and
    /// they are opened with their public keys. Nothing is synced yet. Throws when one can't be, with none brought back. The mock makes none.
    func restoreFoundWallets(_ found: [FoundWallet]) throws -> [Wallet]

    /// Deletes the keys of a wallet that is found (and of any copy of it, which the list leaves out), for good: it was never brought back, so
    /// it has no record. Throws when that can't be done. The mock has none to delete.
    func deleteFoundWallet(_ found: FoundWallet) throws

    /// Removes the wallet from this device: its keys, its saved record, its chain data and its saved prices. Never its iCloud backup.
    /// Throws when that can't be done, with nothing removed. The mock has nothing saved to remove.
    func removeWallet(_ wallet: Wallet) throws

    /// Saves whether the wallet reminds about a backup, and when it last did (`Wallet.remindsToBackUp`, `lastBackupReminder`).
    func saveBackupReminder(of wallet: Wallet)
}

/// Sample wallets from a bundled JSON file, to design and test screens without a real wallet. Never writes anything.
struct MockWalletRepository: WalletRepository {
    var resource = "wallets"
    var bundle: Bundle = .main

    func loadWallets() -> [Wallet] {
        guard let url = bundle.url(forResource: resource, withExtension: "json") else {
            assertionFailure("Missing \(resource).json in bundle")
            return []
        }

        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let data = try Data(contentsOf: url)
            let wallets = try decoder.decode([Wallet].self, from: data)
            for wallet in wallets {
                wallet.backupDate = Self.madeUpBackupDate
                wallet.createdAt = Self.madeUpCreationDate
            }
            return wallets
        } catch {
            assertionFailure("Failed to load \(resource).json: \(error)")
            return []
        }
    }

    func addWallet(
        name: String,
        phrase: RecoveryPhrase,
        passphrase: String?,
        scheme: AddressScheme,
        isImported: Bool,
        appearance: WalletAppearance?,
        id: String?
    ) throws -> Wallet? {
        nil
    }

    /// When the sample wallets were made: 2 Aug 2026.
    private static let madeUpCreationDate = Calendar.current.date(from: DateComponents(year: 2026, month: 8, day: 2))

    /// When the sample wallets were last backed up: 11 Dec 2025.
    private static let madeUpBackupDate = Calendar.current.date(from: DateComponents(year: 2025, month: 12, day: 11))

    /// Made up like the real one's: a look at each of the four address types, taking a different time each, so the progress jumps.
    func findMatch(
        for phrase: RecoveryPhrase,
        passphrase: String?,
        knownScheme: AddressScheme?,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> ImportMatch {
        if let knownScheme { return ImportMatch(scheme: knownScheme, firstAddress: "") }
        if DevSettings.previewLongWaits { // the real wait's length, to design its words with
            for done in 1...3 {
                try? await Task.sleep(for: .seconds(0.5))
                progress(Double(done) / Double(AddressScheme.importOrder.count))
            }
            try? await Task.sleep(for: .seconds(148.5)) // 1.5 s of looks, then the rest of the real wait's 150 s
            if DevSettings.previewImportFails { throw ImportError.unreachable }
            progress(1)
            return ImportMatch(scheme: .bip84, firstAddress: "")
        }
        for done in 1...AddressScheme.importOrder.count {
            try? await Task.sleep(for: .seconds(Double.random(in: mockSchemeLookDuration)))
            progress(Double(done) / Double(AddressScheme.importOrder.count))
        }
        return ImportMatch(scheme: .bip84, firstAddress: "")
    }

    /// How long, in seconds, the mock takes to look at one address type.
    private let mockSchemeLookDuration: ClosedRange<Double> = 0.3...1.0

    /// How long the mock's first sync takes, and how many steps it takes it in.
    private var mockFirstSyncDuration: Double { DevSettings.previewLongWaits ? 150 : 3 }
    private let mockFirstSyncSteps = 100

    /// The sample wallets have nothing to fetch, and their balances are in dollars already. Asked to report progress, it makes a
    /// first sync up: a steady climb, like the real scan's many small steps.
    func refresh(_ wallet: Wallet, usdPerBTC: Decimal, progress: (@Sendable (Double) -> Void)?) async throws {
        guard let progress else { return }
        for step in 1...mockFirstSyncSteps {
            try? await Task.sleep(for: .seconds(mockFirstSyncDuration / Double(mockFirstSyncSteps)))
            progress(Double(step) / Double(mockFirstSyncSteps))
        }
    }

    func feeEstimator(for wallet: Wallet, speed: FeeSpeed) async -> FeeEstimator? { nil }

    func ownsAddress(_ address: String, wallet: Wallet) -> Bool {
        BitcoinAddress.extract(from: address).lowercased() == wallet.address.lowercased()
    }

    func prepareSend(from wallet: Wallet, to address: String, amountBTC: Decimal?, speed: FeeSpeed) async throws -> SendPreview? { nil }

    func send(_ preview: SendPreview, from wallet: Wallet, prices: [String: Decimal]) async throws {}

    func update(_ wallet: Wallet, usdPerBTC: Decimal) {}

    func saveAppearance(of wallet: Wallet) {}

    func saveName(of wallet: Wallet) {}

    func saveOrder(of wallets: [Wallet]) {}

    func recoverySecret(of wallet: Wallet) -> RecoverySecret? { RecoverySecret(phrase: .placeholder, passphrase: nil, scheme: .bip84) }

    func saveBackup(of wallet: Wallet) {}

    func saveBackupReminder(of wallet: Wallet) {}

    func removeWallet(_ wallet: Wallet) throws {}

    func foundWallets() -> [FoundWallet] {
        DevSettings.mockFoundWallets ? FoundWallet.samples : []
    }

    func restoreFoundWallets(_ found: [FoundWallet]) throws -> [Wallet] { [] }

    func deleteFoundWallet(_ found: FoundWallet) throws {}

    func fetchPrices() async throws -> [String: Decimal]? { nil }

    var lastKnownPrices: [String: Decimal]? { SendQuote.mockPrices }
}

/// The wallets made on this device, with their keys in the Keychain and their records in `LiveStorage`.
final class LiveWalletRepository: WalletRepository {
    /// The open wallets' engines, by wallet id, kept to sync them.
    private var engines: [String: WalletEngine] = [:]

    /// The saved wallets, opened with their public keys: no secret is read here. A wallet whose keys can't be found (nothing in the
    /// Keychain, say) is left out for now: finding wallets from before, and asking what to do with them, comes later.
    func loadWallets() -> [Wallet] {
        guard let file = try? LiveStorage.readRecords() else { return [] }
        // A copy of each record is kept with its keys (made again here for wallets from before it was kept).
        mirror(file)
        return file.wallets.compactMap { record in
            guard let keys = publicKeys(of: record) else { return nil }
            return try? makeWallet(from: record, publicKeys: keys)
        }
    }

    /// The wallet's public keys, which it is opened with: the secret isn't read for that. A wallet made before they were kept has them
    /// made from its secret, once, and kept from then on.
    private func publicKeys(of record: WalletRecord) -> WalletPublicKeys? {
        if let kept = try? KeyStore.publicKeys(walletID: record.id) { return kept }
        guard let secret = try? KeyStore.secret(walletID: record.id),
              let made = try? WalletEngine.publicKeys(of: secret, network: record.network, scheme: record.scheme) else { return nil }
        try? KeyStore.savePublicKeys(made, walletID: record.id)
        return made
    }

    func findMatch(
        for phrase: RecoveryPhrase,
        passphrase: String?,
        knownScheme: AddressScheme?,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> ImportMatch {
        guard RecoveryPhrase.isValid(phrase.words) else { throw ImportError.invalidPhrase }
        let secret = WalletSecret(phrase: phrase.words.joined(separator: " "), passphrase: passphrase)
        // The same phrase read the same way is the same wallet, however it was named. Told before the network is asked: it is quick,
        // it works with no servers answering, and it doesn't use up the requests the public servers allow.
        let network = DevSettings.network
        let firstAddresses = try await Task.detached { try WalletImporter.firstAddresses(secret: secret, network: network) }.value
        let here = Set(firstAddresses.values)
        if engines.values.contains(where: { here.contains($0.firstAddress) }) { throw ImportError.alreadyImported }
        // Told which way the wallet is read, there is nothing to look for.
        if let knownScheme, let first = firstAddresses[knownScheme] { return ImportMatch(scheme: knownScheme, firstAddress: first) }
        return try await WalletImporter.findMatch(secret: secret, network: network, progress: progress)
    }

    func addWallet(
        name: String,
        phrase: RecoveryPhrase,
        passphrase: String?,
        scheme: AddressScheme,
        isImported: Bool,
        appearance: WalletAppearance?,
        id: String?
    ) throws -> Wallet? {
        let secret = WalletSecret(phrase: phrase.words.joined(separator: " "), passphrase: passphrase)
        // The look it comes with (from a backup), as this version knows it, or a new wallet's.
        let look = (appearance ?? .newWallet).resolved
        let record = WalletRecord(
            id: id ?? UUID().uuidString,
            name: name,
            themeID: look.theme.id,
            variantID: look.variant.id,
            network: DevSettings.network,
            scheme: scheme,
            createdAt: .now
        )

        // Opening it first checks the phrase before anything is saved. From then on it is opened with its public keys.
        let keys = try WalletEngine.publicKeys(of: secret, network: record.network, scheme: scheme)
        let wallet = try makeWallet(from: record, publicKeys: keys, isKnownEmpty: !isImported)

        try KeyStore.save(secret, walletID: record.id)
        do {
            try KeyStore.savePublicKeys(keys, walletID: record.id)
            var file = try LiveStorage.readRecords()
            file.wallets.append(record)
            try LiveStorage.writeRecords(file)
            mirror(file)
        } catch {
            // The keys must not stay behind without a record that points to them.
            try? KeyStore.delete(walletID: record.id)
            throw error
        }
        return wallet
    }

    func fetchPrices() async throws -> [String: Decimal]? {
        try await PriceService.fetchPrices()
    }

    var lastKnownPrices: [String: Decimal]? { PriceService.lastKnownPrices }

    func refresh(_ wallet: Wallet, usdPerBTC: Decimal, progress: (@Sendable (Double) -> Void)?) async throws {
        guard let engine = engines[wallet.id] else { return }
        // The network is waited for off the main thread.
        try await Task.detached { try engine.sync(progress: progress) }.value
        // The balance is set now, but what is new in the history waits for `update`, called when the screen has settled, so
        // the row slides in where it can be seen. The first sync of an imported wallet shows it all at once, behind the loading.
        apply(engine, to: wallet, usdPerBTC: usdPerBTC, includingTransactions: !wallet.hasSynced)
        wallet.hasSynced = true
    }

    func ownsAddress(_ address: String, wallet: Wallet) -> Bool {
        engines[wallet.id]?.ownsAddress(address) ?? (address == wallet.address)
    }

    func feeEstimator(for wallet: Wallet, speed: FeeSpeed) async -> FeeEstimator? {
        guard let engine = engines[wallet.id],
              let rate = try? await FeeService.satsPerVByte(speed: speed, network: engine.network) else { return nil }
        return FeeEstimator(
            satsPerVByte: rate, coins: engine.spendableCoinSats(), maxFeeSats: maxFeeSats
        )
    }

    /// The most a payment's fee may come to, in satoshis at the last known price (`FeeService.maxFeeUSD`), or nil with no price.
    private var maxFeeSats: UInt64? {
        FeeService.maxFeeSats(usdPerBTC: PriceService.lastKnownPrices?["USD"] ?? 0)
    }

    func prepareSend(from wallet: Wallet, to address: String, amountBTC: Decimal?, speed: FeeSpeed) async throws -> SendPreview? {
        guard let engine = engines[wallet.id] else { throw SendError.failed }
        let rate: UInt64
        do {
            rate = try await FeeService.satsPerVByte(speed: speed, network: engine.network)
        } catch {
            throw SendError.unreachable
        }
        let sats = amountBTC.map { UInt64(truncating: NSDecimalNumber(decimal: $0 * 100_000_000)) }
        let prepared = try engine.prepareSend(to: address, amountSats: sats, satsPerVByte: rate, maxFeeSats: maxFeeSats)
        return SendPreview(
            address: address,
            amountBTC: Decimal(prepared.amountSats) / 100_000_000,
            feeBTC: Decimal(prepared.feeSats) / 100_000_000,
            prepared: prepared
        )
    }

    func send(_ preview: SendPreview, from wallet: Wallet, prices: [String: Decimal]) async throws {
        guard let engine = engines[wallet.id], let prepared = preview.prepared else { throw SendError.failed }
        // The secret is read now, for the moment of signing (the person has been approved: `AppLock.authorize`), and not kept: nothing
        // holds it once the payment is signed. Signing and the network are waited for off the main thread. The engine knows of the
        // payment afterwards, but the wallet isn't told: the row slides in when the send screen has closed.
        guard let secret = try? KeyStore.secret(walletID: wallet.id) else { throw SendError.failed }
        let txid = try await Task.detached { try engine.signAndBroadcast(prepared, secret: secret) }.value
        // Kept at the prices the person saw, so the details read the amount they typed. Saved before the screen brings the row in, which
        // finds it by id. With no price known there is nothing to keep, and the hourly price is fetched as for any transaction.
        if prices["USD"] != nil { PriceHistory.save(prices, for: [txid]) }
    }

    /// Sets what the engine knows on the wallet, in dollars at `usdPerBTC`. Also for a new price alone, without a sync.
    func update(_ wallet: Wallet, usdPerBTC: Decimal) {
        guard let engine = engines[wallet.id] else { return }
        apply(engine, to: wallet, usdPerBTC: usdPerBTC)
    }

    func saveAppearance(of wallet: Wallet) {
        changeRecords("the theme of \(wallet.name)") { file in
            guard let index = file.wallets.firstIndex(where: { $0.id == wallet.id }) else { return }
            file.wallets[index].themeID = wallet.theme.id
            file.wallets[index].variantID = wallet.variant.id
        }
    }

    func saveName(of wallet: Wallet) {
        changeRecords("the name of \(wallet.name)") { file in
            guard let index = file.wallets.firstIndex(where: { $0.id == wallet.id }) else { return }
            file.wallets[index].name = wallet.name
        }
    }

    func saveOrder(of wallets: [Wallet]) {
        changeRecords("the order of the wallets") { file in
            let place = Dictionary(uniqueKeysWithValues: wallets.enumerated().map { ($1.id, $0) })
            // A record that isn't among them (none should be) stays after the others.
            file.wallets.sort { (place[$0.id] ?? .max) < (place[$1.id] ?? .max) }
        }
    }

    func recoverySecret(of wallet: Wallet) -> RecoverySecret? {
        guard let secret = try? KeyStore.secret(walletID: wallet.id) else { return nil }
        let scheme = (try? LiveStorage.readRecords())?.wallets.first { $0.id == wallet.id }?.scheme
        return RecoverySecret(
            phrase: RecoveryPhrase(words: secret.phrase.split(separator: " ").map(String.init)),
            passphrase: secret.passphrase,
            scheme: scheme
        )
    }

    func saveBackup(of wallet: Wallet) {
        changeRecords("the backup of \(wallet.name)") { file in
            guard let index = file.wallets.firstIndex(where: { $0.id == wallet.id }) else { return }
            file.wallets[index].backupDate = wallet.backupDate
        }
    }

    func foundWallets() -> [FoundWallet] {
        let known = Set((try? LiveStorage.readRecords())?.wallets.map(\.id) ?? [])
        let candidates = KeyStore.walletIDs().filter { !known.contains($0) }.compactMap { id -> (wallet: FoundWallet, address: String, isNamed: Bool)? in
            guard let found = foundKeys(of: id) else { return nil }
            let wallet = FoundWallet(
                id: id,
                name: found.record.name,
                detail: found.firstAddress.abbreviated(prefix: 4, suffix: 4),
                appearance: WalletAppearance(themeID: found.record.themeID, variantID: found.record.variantID),
                address: found.firstAddress,
                // A made-up record (nothing kept but the keys) has made-up dates too.
                createdAt: found.hasName ? found.record.createdAt : nil
            )
            return (wallet, found.firstAddress, found.hasName)
        }
        return FoundWallet.unique(candidates).sorted { $0.name < $1.name }
    }

    func deleteFoundWallet(_ found: FoundWallet) throws {
        // Every copy of the wallet that has no record (the list shows one of them), so none is offered in its place afterwards.
        let known = Set((try? LiveStorage.readRecords())?.wallets.map(\.id) ?? [])
        let address = foundKeys(of: found.id)?.firstAddress
        var ids: Set<String> = [found.id]
        if let address {
            for id in KeyStore.walletIDs() where !known.contains(id) && foundKeys(of: id)?.firstAddress == address { ids.insert(id) }
        }
        for id in ids {
            try KeyStore.delete(walletID: id)
            LiveStorage.deleteDatabase(walletID: id)
        }
    }

    func restoreFoundWallets(_ found: [FoundWallet]) throws -> [Wallet] {
        try LiveStorage.prepareDirectory()
        var records: [WalletRecord] = []
        var wallets: [Wallet] = []
        do {
            for wallet in found {
                guard let keys = foundKeys(of: wallet.id) else { throw KeyStore.KeyStoreError.unexpectedStatus(errSecItemNotFound) }
                // Not known to be empty: what it holds is looked for.
                wallets.append(try makeWallet(from: keys.record, publicKeys: keys.publicKeys, isKnownEmpty: false))
                records.append(keys.record)
                try? KeyStore.savePublicKeys(keys.publicKeys, walletID: wallet.id)
            }
            var file = try LiveStorage.readRecords()
            file.wallets.append(contentsOf: records)
            try LiveStorage.writeRecords(file)
            mirror(file)
        } catch {
            for record in records { engines[record.id] = nil }
            throw error
        }
        return wallets
    }

    /// What is kept for a wallet that is found: its record (from the copy kept with its keys, or made from what the keys say, with a name
    /// made from its address), its public keys (kept, or made from its secret) and its first address. Nil when it has no secret, or is for
    /// another network than this build's: a signet build doesn't offer the main network's wallets, nor the other way round.
    private func foundKeys(of id: String) -> (record: WalletRecord, publicKeys: WalletPublicKeys, firstAddress: String, hasName: Bool)? {
        guard let secret = try? KeyStore.secret(walletID: id) else { return nil }
        let kept = try? KeyStore.record(walletID: id)
        let keys: WalletPublicKeys
        if let stored = try? KeyStore.publicKeys(walletID: id) {
            keys = stored
        } else {
            let network = kept?.network ?? DevSettings.network
            guard let made = try? WalletEngine.publicKeys(of: secret, network: network, scheme: kept?.scheme ?? .bip84) else { return nil }
            keys = made
        }
        let network = kept?.network ?? keys.network ?? DevSettings.network
        guard network == DevSettings.network, let firstAddress = try? WalletEngine.firstAddress(of: keys, network: network) else { return nil }
        let record = kept ?? WalletRecord(
            id: id,
            name: FoundWallet.generatedName(for: firstAddress),
            themeID: WalletAppearance.newWallet.themeID,
            variantID: WalletAppearance.newWallet.variantID,
            network: network,
            scheme: keys.scheme ?? .bip84,
            createdAt: .now
        )
        // A name the app made up, and saved when it brought the wallet back before, isn't one the person gave it.
        let hasName = kept.map { $0.name != FoundWallet.generatedName(for: firstAddress) } ?? false
        return (record, keys, firstAddress, hasName)
    }

    func removeWallet(_ wallet: Wallet) throws {
        // The keys go first, as they are what matters: a failure there stops it with everything as it was. If the record can't then be
        // written, the keys are put back, so the wallet isn't left on the screen with nothing to sign with.
        let secret = try KeyStore.secret(walletID: wallet.id)
        try KeyStore.delete(walletID: wallet.id)
        do {
            var file = try LiveStorage.readRecords()
            file.wallets.removeAll { $0.id == wallet.id }
            try LiveStorage.writeRecords(file)
        } catch {
            if let secret { try? KeyStore.save(secret, walletID: wallet.id) }
            throw error
        }
        engines[wallet.id] = nil
        LiveStorage.deleteDatabase(walletID: wallet.id)
        PriceHistory.remove(for: wallet.transactions.map(\.id))
    }

    func saveBackupReminder(of wallet: Wallet) {
        changeRecords("the backup reminder of \(wallet.name)") { file in
            guard let index = file.wallets.firstIndex(where: { $0.id == wallet.id }) else { return }
            file.wallets[index].remindsToBackUp = wallet.remindsToBackUp
            file.wallets[index].lastBackupReminder = wallet.lastBackupReminder
        }
    }

    /// Keeps a copy of each record with its wallet's keys, so a fresh install that finds the keys can bring the wallet back as it was.
    private func mirror(_ file: WalletRecordsFile) {
        for record in file.wallets { try? KeyStore.saveRecord(record) }
    }

    /// Changes the saved records and writes them back. A change that can't be saved stays on screen for this launch, and is only
    /// lost for the next, so it isn't an error for the person.
    private func changeRecords(_ what: String, _ change: (inout WalletRecordsFile) -> Void) {
        do {
            var file = try LiveStorage.readRecords()
            change(&file)
            try LiveStorage.writeRecords(file)
            mirror(file)
        } catch {
            #if DEBUG
            print("Couldn't save \(what): \(error)")
            #endif
        }
    }

    private func apply(_ engine: WalletEngine, to wallet: Wallet, usdPerBTC: Decimal, includingTransactions: Bool = true) {
        wallet.balanceBTC = engine.balanceBTC
        wallet.balanceUSD = SendQuote.rounded(wallet.balanceBTC * usdPerBTC, places: 2)
        // What a sync found may have used the address: the one to receive at is the next.
        if let next = try? engine.receiveAddress(), next != wallet.address { wallet.address = next }
        if includingTransactions {
            wallet.setTransactions(pricedTransactions(of: engine, usdPerBTC: usdPerBTC))
            fetchMissingPrices(for: wallet)
        }
    }

    /// The engine's transactions of the last 6 months (`PriceHistory.cutoff`), and any that is pending whatever its date, with the
    /// prices at the time that are saved already.
    private func pricedTransactions(of engine: WalletEngine, usdPerBTC: Decimal) -> [WalletTransaction] {
        let cutoff = PriceHistory.cutoff
        return WalletTransaction.inHistory(engine.transactions(usdPerBTC: usdPerBTC), after: cutoff).map { transaction in
            var priced = transaction
            priced.pricesAtTime = PriceHistory.prices(for: transaction.id)
            return priced
        }
    }

    /// The wallets whose missing prices are being fetched, so one is not fetched twice at once.
    private var pricing: Set<String> = []

    /// Fetches, in the background, the price at the time of the transactions that have none, newest first and a few at a time, and
    /// puts them on the wallet as they arrive. The transactions in the same hour share one request. When a request fails (no
    /// connection, or the service is limiting) it stops, and the next sync tries again; until then the amounts are at today's price.
    private func fetchMissingPrices(for wallet: Wallet) {
        guard !pricing.contains(wallet.id) else { return }
        let missing = wallet.transactions.filter(\.isAwaitingPrice)
        guard !missing.isEmpty else { return }

        let hour: TimeInterval = 3600
        // A pending transaction is priced as first seen, a confirmed one when it was confirmed: either way its date.
        let byHour = Dictionary(grouping: missing) { floor($0.date.timeIntervalSince1970 / hour) * hour }
        let hours = byHour.keys.sorted(by: >)
        let parallelRequests = 3

        pricing.insert(wallet.id)
        Task {
            defer { pricing.remove(wallet.id) }
            for start in stride(from: 0, to: hours.count, by: parallelRequests) {
                let batch = hours[start..<min(start + parallelRequests, hours.count)]
                let fetched = await withTaskGroup(of: (TimeInterval, [String: Decimal]?).self) { group in
                    for time in batch {
                        group.addTask { (time, try? await PriceService.prices(at: Date(timeIntervalSince1970: time))) }
                    }
                    var results: [TimeInterval: [String: Decimal]] = [:]
                    for await (time, prices) in group { if let prices { results[time] = prices } }
                    return results
                }
                var forTransactions: [String: [String: Decimal]] = [:]
                for (time, prices) in fetched {
                    let ids = byHour[time, default: []].map(\.id)
                    // One already kept (a payment sent here, at the price the person saw, may have been saved while this was fetched)
                    // is not replaced by the hour's.
                    PriceHistory.save(prices, for: ids.filter { PriceHistory.prices(for: $0) == nil })
                    for id in ids { forTransactions[id] = PriceHistory.prices(for: id) ?? prices }
                }
                wallet.setPricesAtTime(forTransactions)
                if fetched.count < batch.count { break }
            }
        }
    }

    private func makeWallet(from record: WalletRecord, publicKeys: WalletPublicKeys, isKnownEmpty: Bool = false) throws -> Wallet {
        // Its chain file is opened here: the folder is first made as it should be (out of backups, protected).
        try LiveStorage.prepareDirectory()
        let engine = try WalletEngine(
            publicKeys: publicKeys,
            network: record.network,
            scheme: record.scheme,
            // A wallet just made has nothing to look for: its first sync is a short one.
            isNewWallet: isKnownEmpty,
            databaseURL: LiveStorage.databaseURL(walletID: record.id)
        )
        engines[record.id] = engine
        let price = PriceService.lastKnownPrices?["USD"] ?? 0
        let theme = Theme.matching(id: record.themeID) ?? Theme.all[0]
        let wallet = Wallet(
            id: record.id,
            name: record.name,
            address: try engine.receiveAddress(),
            theme: theme,
            variant: theme.variant(id: record.variantID),
            balanceUSD: SendQuote.rounded(engine.balanceBTC * price, places: 2),
            balanceBTC: engine.balanceBTC,
            transactions: pricedTransactions(of: engine, usdPerBTC: price),
            // One opened again has what the last sync found. A new one has nothing to find. An imported one has not been looked at.
            hasSynced: isKnownEmpty || engine.hasSyncedBefore
        )
        wallet.backupDate = record.backupDate
        wallet.createdAt = record.createdAt
        wallet.remindsToBackUp = record.remindsToBackUp
        wallet.lastBackupReminder = record.lastBackupReminder
        return wallet
    }
}
