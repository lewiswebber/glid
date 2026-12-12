//
//  WalletEngine.swift
//  Glid
//

import BitcoinDevKit
import Foundation

/// One real wallet's chain state, kept by BDK. It is the only place the app talks to BDK for a wallet.
///
/// The wallet is open **with public keys only** (`WalletPublicKeys`): it can show what the wallet holds, make addresses and build a
/// payment, but it holds nothing that can sign. The secret is read from the Keychain for the moment of signing (`signAndBroadcast`) and
/// not kept.
///
/// A new wallet's addresses are native segwit (BIP84, "bc1q…"); an imported one may use another `AddressScheme`. BDK saves what it learns about the chain (its addresses and
/// transactions) in a SQLite file of its own, apart from the wallet record.
final class WalletEngine {
    // BDK keeps its own state behind a lock, so these can be used from the background thread `sync()` runs on.
    private nonisolated let wallet: BitcoinDevKit.Wallet
    private nonisolated let persister: Persister
    nonisolated let network: BitcoinNetwork
    /// How its addresses are derived, which signing needs to make the same keys again.
    private nonisolated let scheme: AddressScheme
    /// Whether it was made just now, with nothing on the chain to find: its first sync then only looks at the address it has, and not at
    /// the dozens a first scan goes through (the public servers only allow so many requests an hour). A wallet that is opened again
    /// before that sync has finished isn't known to be new, and does the full scan, which is safe.
    private nonisolated let isNewWallet: Bool
    /// Only one sync at a time: a second one waits for the first instead of repeating its requests.
    private nonisolated let syncLock = NSLock()

    /// Opens the wallet with its public keys, from the saved chain state if there is one (which was made by the same wallet, whether
    /// it was opened with its secret before or not), else as a new wallet.
    init(
        publicKeys: WalletPublicKeys,
        network: BitcoinNetwork,
        scheme: AddressScheme = .bip84,
        isNewWallet: Bool = false,
        databaseURL: URL
    ) throws {
        let receiving = try Descriptor(descriptor: publicKeys.receiving, networkKind: network.bdkNetworkKind)
        let change = try Descriptor(descriptor: publicKeys.change, networkKind: network.bdkNetworkKind)

        try FileManager.default.createDirectory(at: databaseURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let persister = try Persister.newSqlite(path: databaseURL.path)
        do {
            wallet = try BitcoinDevKit.Wallet.load(descriptor: receiving, changeDescriptor: change, persister: persister)
        } catch {
            // Nothing saved yet (the first time this wallet is opened).
            wallet = try BitcoinDevKit.Wallet(descriptor: receiving, changeDescriptor: change, network: network.bdkNetwork, persister: persister)
        }
        self.persister = persister
        self.network = network
        self.scheme = scheme
        self.isNewWallet = isNewWallet
    }

    /// The public keys of a wallet, made from its secret: what it is opened with from then on, so the secret needn't be read again until
    /// a payment is signed. Throws if the phrase isn't a valid one.
    nonisolated static func publicKeys(of secret: WalletSecret, network: BitcoinNetwork, scheme: AddressScheme) throws -> WalletPublicKeys {
        let key = try secretKey(of: secret, network: network)
        return WalletPublicKeys(
            receiving: scheme.descriptor(secretKey: key, keychain: .external, networkKind: network.bdkNetworkKind).asPublic().description,
            change: scheme.descriptor(secretKey: key, keychain: .internal, networkKind: network.bdkNetworkKind).asPublic().description
        )
    }

    /// The first receiving address of a wallet, made from its public keys alone: what tells one wallet from another.
    nonisolated static func firstAddress(of keys: WalletPublicKeys, network: BitcoinNetwork) throws -> String {
        let descriptor = try Descriptor(descriptor: keys.receiving, networkKind: network.bdkNetworkKind)
        let wallet = try BitcoinDevKit.Wallet.createSingle(descriptor: descriptor, network: network.bdkNetwork, persister: Persister.newInMemory())
        return wallet.peekAddress(keychain: .external, index: 0).address.description
    }

    private nonisolated static func secretKey(of secret: WalletSecret, network: BitcoinNetwork) throws -> DescriptorSecretKey {
        let mnemonic = try Mnemonic.fromString(mnemonic: secret.phrase)
        return DescriptorSecretKey(networkKind: network.bdkNetworkKind, mnemonic: mnemonic, password: secret.passphrase)
    }

    /// The address to receive at: the first one that hasn't received anything yet. A new one only appears after the
    /// current one has been paid, and every earlier address keeps working.
    func receiveAddress() throws -> String {
        let info = wallet.nextUnusedAddress(keychain: .external)
        // Revealing an address changes the wallet's state, so it is saved: it must not be handed out again as new.
        _ = try wallet.persist(persister: persister)
        return info.address.description
    }

    /// What the wallet can spend now, in BTC, as last synced: confirmed money, and the change of a payment sent that hasn't
    /// confirmed yet. A payment on its way in doesn't count until it is in a block, as it can still be replaced. A payment on its way
    /// out is taken off at once.
    var balanceBTC: Decimal {
        Self.btc(sats: wallet.balance().trustedSpendable.toSat())
    }
}

extension WalletEngine {
    /// How many unused addresses in a row end the first scan of each of the two chains.
    fileprivate nonisolated static let firstScanStopGap: UInt64 = 20
    /// The longest a first scan (every address of a wallet with a history, dozens to hundreds of requests) is given on one server.
    /// A scan cut off at 30 seconds was thrown away whole and started again on the next server, so an old wallet never finished
    /// (seen on a phone, 2026-12-12, on slow public servers). A later sync still gives up after 15 seconds.
    fileprivate nonisolated static let firstScanTimeLimit = 150.0

    /// The wallet's first receiving address, which never changes: what tells one wallet from another.
    var firstAddress: String {
        wallet.peekAddress(keychain: .external, index: 0).address.description
    }

    /// Whether `address` is one of the wallet's own, any it has handed out before included (they all keep working), worked out on the
    /// phone from its public keys, with no network.
    func ownsAddress(_ address: String) -> Bool {
        guard let parsed = try? Address(address: BitcoinAddress.extract(from: address), network: network.bdkNetwork) else { return false }
        return wallet.isMine(script: parsed.scriptPubkey())
    }

    /// Whether the wallet has been synced with the network before, so what it holds is known and not just empty because nothing has
    /// been fetched yet.
    nonisolated var hasSyncedBefore: Bool {
        wallet.latestCheckpoint().height > 0
    }

    /// Whether the wallet has ever received anything, as last synced.
    nonisolated var hasHistory: Bool {
        !wallet.transactions().isEmpty
    }

    /// Everything the wallet holds, pending included, in satoshis, as last synced.
    nonisolated var totalSats: UInt64 {
        wallet.balance().total.toSat()
    }

    /// Asks the Esplora servers what happened on the wallet's addresses and saves it. The first time it scans every
    /// address (until a run of unused ones, which is dozens of requests), later it only checks the addresses already known, as it does the
    /// first time of a wallet that was just made (`isNewWallet`). The servers are tried in
    /// order, and an error is thrown only when all of them failed.
    ///
    /// It blocks until the network has answered, so call it off the main thread. `progress` is told how much of the first scan is
    /// done (0 to 1, never quite 1: the caller knows when it is over); a later sync is quick and reports nothing.
    nonisolated func sync(progress: (@Sendable (Double) -> Void)? = nil) throws {
        syncLock.lock()
        defer { syncLock.unlock() }

        var lastError: Error?
        for url in ChainServers.ordered(for: network) {
            do {
                // A server that doesn't answer in time is given up on, and the next one tried.
                let isFirstScan = wallet.latestCheckpoint().height == 0 && !isNewWallet
                let update: Update = try timeLimited(seconds: isFirstScan ? Self.firstScanTimeLimit : 15) { [wallet] in
                    let client = EsploraClient(url: url)
                    if isFirstScan {
                        var scan = wallet.startFullScan()
                        if let progress {
                            scan = try scan.inspectSpksForAllKeychains(inspector: ScanProgress(stopGap: Self.firstScanStopGap, report: progress))
                        }
                        return try client.fullScan(request: try scan.build(), stopGap: Self.firstScanStopGap, parallelRequests: 4)
                    }
                    return try client.sync(request: try wallet.startSyncWithRevealedSpks().build(), parallelRequests: 4)
                }
                try wallet.applyUpdate(update: update)
                _ = try wallet.persist(persister: persister)
                ChainServers.reportSuccess(url)
                return
            } catch {
                lastError = error
                ChainServers.reportFailure(url, error: error)
            }
        }
        if let lastError { throw lastError }
    }

    /// The wallet's transactions as the app shows them, in no particular order (the wallet sorts them), with their amounts
    /// in dollars at `usdPerBTC`: today's price, not the price on the day (that is added from `PriceHistory`).
    func transactions(usdPerBTC: Decimal) -> [WalletTransaction] {
        wallet.transactions().map { canonical in
            let tx = canonical.transaction
            let values = wallet.sentAndReceived(tx: tx)
            let sent = values.sent.toSat()
            let received = values.received.toSat()
            let fee = (try? wallet.calculateFee(tx: tx))?.toSat()

            // More came in than went out: a payment received. Otherwise one sent: what left, less the change that came
            // back and the fee, which is the part the other side got.
            let kind: WalletTransaction.Kind = received >= sent ? .received : .sent
            let sats = kind == .received ? received - sent : (sent - received).subtractingReportingOverflow(fee ?? 0).partialValue
            let outputs = tx.output()
            // The other side of a payment sent is the output that isn't the wallet's. Who sent a payment received isn't known (it
            // would take the inputs' earlier transactions), and the outputs that are the wallet's are its own: no address.
            let counterpartyScript = kind == .sent ? outputs.first { !wallet.isMine(script: $0.scriptPubkey) }?.scriptPubkey : nil
            let address = counterpartyScript.flatMap { try? Address.fromScript(script: $0, network: network.bdkNetwork).description }

            let date: Date
            let status: WalletTransaction.Status
            switch canonical.chainPosition {
            case .confirmed(let confirmation, _):
                date = Date(timeIntervalSince1970: TimeInterval(confirmation.confirmationTime))
                status = .completed
            case .unconfirmed(let seen):
                date = seen.map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? .now
                status = .pending
            }

            let txid = tx.computeTxid().description
            let amountBTC = Self.btc(sats: sats)
            let feeBTC = kind == .sent ? fee.map(Self.btc(sats:)) : nil
            return WalletTransaction(
                id: txid,
                kind: kind,
                address: address,
                date: date,
                amountUSD: SendQuote.rounded(amountBTC * usdPerBTC, places: 2),
                status: status,
                chain: WalletTransaction.ChainDetails(
                    amountBTC: amountBTC,
                    feeBTC: feeBTC,
                    feeUSD: feeBTC.map { SendQuote.rounded($0 * usdPerBTC, places: 2) },
                    txid: txid
                )
            )
        }
    }

    private nonisolated static func btc(sats: UInt64) -> Decimal {
        Decimal(sats) / 100_000_000
    }
}

/// Counts the addresses a first scan has looked at, and turns that into how much is done. A wallet with no history is over
/// after `stopGap` on each of its two chains, which is most of the bar; one with history goes on, and the bar creeps toward its
/// end the further it does, as how far it goes isn't known.
private final class ScanProgress: FullScanScriptInspector, @unchecked Sendable {
    private let expected: Double
    private let report: @Sendable (Double) -> Void
    private let lock = NSLock()
    private var checked = 0.0
    private var reportedPercent = -1

    init(stopGap: UInt64, report: @escaping @Sendable (Double) -> Void) {
        expected = Double(stopGap) * 2
        self.report = report
    }

    func inspect(keychain: KeychainKind, index: UInt32, script: Script) {
        lock.lock()
        checked += 1
        let fraction = checked <= expected ? 0.9 * checked / expected : 0.9 + 0.09 * (1 - expected / checked)
        let percent = Int(fraction * 100)
        let isNew = percent > reportedPercent
        if isNew { reportedPercent = percent }
        lock.unlock()
        // Only each whole percent, so a scan over hundreds of addresses doesn't make hundreds of updates.
        if isNew { report(fraction) }
    }
}

/// A payment built and waiting to be signed and sent. It is what the review shows: what goes to the address, and the fee.
struct PreparedSend: @unchecked Sendable {
    fileprivate let psbt: Psbt
    let address: String
    let amountSats: UInt64
    let feeSats: UInt64
}

extension WalletEngine {
    /// The coins that can be spent: confirmed ones, and the change of a payment sent that is still on its way. Coins another person
    /// has sent that haven't confirmed yet can still be replaced, so they stay out.
    private func spendableOutputs() -> [LocalOutput] {
        wallet.listUnspent().filter { output in
            guard !output.isSpent else { return false }
            switch output.chainPosition {
            case .confirmed: return true
            case .unconfirmed: return output.keychain == .internal
            }
        }
    }

    /// What each coin that can be spent holds, in satoshis, the largest first (see `FeeEstimator`).
    func spendableCoinSats() -> [UInt64] {
        spendableOutputs().map { $0.txout.value.toSat() }.sorted(by: >)
    }

    /// Tells the wallet of transactions without asking a server, as if it had seen them on the network. Nothing in the app uses it: it is
    /// how a payment is built with no network, so the send edge cases (the whole balance, dust, a fee over the amount) can be tested.
    func applyUnconfirmed(_ transactions: [UnconfirmedTx]) {
        wallet.applyUnconfirmedTxs(unconfirmedTxs: transactions)
    }

    /// Builds a payment of `amountSats` to `address` at `satsPerVByte`, or of everything the wallet can spend when
    /// `amountSats` is nil (the fee comes out of it). A payment whose fee would pass `maxFeeSats` (`FeeService.maxFeeSats`) is built
    /// again at a lower rate, which is never under 1. Nothing is signed or sent yet. Throws a `SendError`.
    func prepareSend(
        to address: String, amountSats: UInt64?, satsPerVByte: UInt64, maxFeeSats: UInt64? = nil
    ) throws -> PreparedSend {
        guard let destination = try? Address(address: address, network: network.bdkNetwork) else { throw SendError.invalidAddress }
        let script = destination.scriptPubkey()

        let spendable = spendableOutputs()
        let spendableSats = spendable.reduce(UInt64(0)) { $0 + $1.txout.value.toSat() }
        let stillArriving = wallet.balance().total.toSat() > spendableSats
        guard !spendable.isEmpty else { throw stillArriving ? SendError.balanceStillArriving : SendError.notEnoughFunds }

        func build(at rate: UInt64) throws -> Psbt {
            var builder = TxBuilder()
                .feeRate(feeRate: try FeeRate.fromSatPerVb(satVb: rate))
                .addUtxos(outpoints: spendable.map(\.outpoint))
                .manuallySelectedOnly()
            if let amountSats {
                builder = builder.addRecipient(script: script, amount: Amount.fromSat(satoshi: amountSats))
            } else {
                builder = builder.drainWallet().drainTo(script: script)
            }
            do {
                return try builder.finish(wallet: wallet)
            } catch let error as CreateTxError {
                switch error {
                case .OutputBelowDustLimit: throw SendError.tooSmall
                case .InsufficientFunds, .NoUtxosSelected, .CoinSelection:
                    throw stillArriving ? SendError.balanceStillArriving : SendError.notEnoughFunds
                default: throw SendError.failed
                }
            }
        }

        var psbt = try build(at: satsPerVByte)
        var fee = try psbt.fee()
        // The size is only known once the coins are chosen, so a fee over the limit is worked back to the size and built again lower.
        let lowered = FeeService.cappedRate(satsPerVByte, vbytes: Double(fee) / Double(satsPerVByte), maxFeeSats: maxFeeSats)
        if lowered < satsPerVByte {
            psbt = try build(at: lowered)
            fee = try psbt.fee()
        }
        // Everything that can be spent, less the fee, when it is all of it that is sent.
        let sats = amountSats ?? spendableSats.subtractingReportingOverflow(fee).partialValue
        // A payment that costs more to send than it sends is turned back, whatever the rate is.
        guard fee <= sats else { throw SendError.feeTooHigh }
        return PreparedSend(psbt: psbt, address: address, amountSats: sats, feeSats: fee)
    }

    /// Signs `psbt` with the keys of `secret`, in a wallet that lives only for this and holds nothing else (the wallet that is open has
    /// public keys only). Throws if the secret isn't this wallet's, which it checks by its first address before it signs anything.
    nonisolated func sign(_ psbt: Psbt, with secret: WalletSecret) throws -> Bool {
        let signer = try Self.signingWallet(secret: secret, network: network, scheme: scheme)
        guard signer.peekAddress(keychain: .external, index: 0).address.description
                == wallet.peekAddress(keychain: .external, index: 0).address.description else { throw SendError.failed }
        return try signer.sign(psbt: psbt)
    }

    /// A wallet with the private keys, in memory only: it knows nothing of the chain, which is all a signature needs (the payment brings
    /// what it spends).
    nonisolated static func signingWallet(secret: WalletSecret, network: BitcoinNetwork, scheme: AddressScheme) throws -> BitcoinDevKit.Wallet {
        let key = try secretKey(of: secret, network: network)
        return try BitcoinDevKit.Wallet(
            descriptor: scheme.descriptor(secretKey: key, keychain: .external, networkKind: network.bdkNetworkKind),
            changeDescriptor: scheme.descriptor(secretKey: key, keychain: .internal, networkKind: network.bdkNetworkKind),
            network: network.bdkNetwork,
            persister: try Persister.newInMemory()
        )
    }

    /// What the network's refusal of a payment means for the person, from the words the server gave: what it spends is spent already (the
    /// wallet is behind), the fee is too low, the amount is dust; anything else is only a no.
    nonisolated static func refusal(for message: String) -> SendError {
        let text = message.lowercased()
        if ["missingorspent", "missing-inputs", "already spent", "already-spent", "conflict", "bad-txns-inputs"].contains(where: text.contains) {
            return .outOfDate
        }
        if ["min relay fee", "mempool min fee", "insufficient fee", "fee not met", "too-low"].contains(where: text.contains) {
            return .feeTooLow
        }
        if text.contains("dust") { return .tooSmall }
        return .rejected
    }

    /// Signs the payment with the wallet's secret, which the caller has just read and doesn't keep, and sends it to the network, then
    /// syncs so it shows as pending. The servers are tried in order. It blocks while the network answers, so call it off the main thread.
    /// Returns the payment's transaction id, worked out once it is signed (a legacy address's id depends on its signature).
    nonisolated func signAndBroadcast(_ prepared: PreparedSend, secret: WalletSecret) throws -> String {
        guard try sign(prepared.psbt, with: secret) else { throw SendError.failed }
        let transaction = try prepared.psbt.extractTx()

        var broadcast = false
        var refusal: SendError?
        for url in ChainServers.ordered(for: network) {
            do {
                try timeLimited(seconds: 20) { try EsploraClient(url: url).broadcast(transaction: transaction) }
                ChainServers.reportSuccess(url)
                broadcast = true
                break
            } catch EsploraError.HttpResponse(_, let message) where message.lowercased().contains("already") {
                // An earlier try that was given up on got through: the network has the payment.
                broadcast = true
                break
            } catch let error as EsploraError where ChainServers.isBusy(error) {
                // Too many requests to this one: not a no to the payment, and another server may take it.
                ChainServers.reportFailure(url, error: error)
                continue
            } catch EsploraError.HttpResponse(let status, let message) {
                // The server was reached and said no. Another server would say the same.
                #if DEBUG
                print("The payment was refused by \(url): \(status) \(message)")
                #endif
                refusal = Self.refusal(for: message)
                break
            } catch {
                ChainServers.reportFailure(url)
                continue
            }
        }
        guard broadcast else { throw refusal ?? SendError.unreachable }
        // The wallet learns of its own payment (and its change) from the network. Not being able to sync right now doesn't
        // undo the payment: the next sync finds it.
        try? sync()
        // A server that took the payment may not list it yet, or the sync may have failed or asked another server. The wallet is told of
        // the payment itself, so the balance and the pending row are there when the person gets back to the screen, not after a refresh.
        // If the sync already found it, this changes nothing.
        syncLock.lock()
        defer { syncLock.unlock() }
        wallet.applyUnconfirmedTxs(unconfirmedTxs: [UnconfirmedTx(tx: transaction, lastSeen: UInt64(Date().timeIntervalSince1970))])
        _ = try? wallet.persist(persister: persister)
        return transaction.computeTxid().description
    }
}
