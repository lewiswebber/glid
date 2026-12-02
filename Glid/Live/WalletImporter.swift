//
//  WalletImporter.swift
//  Glid
//

import BitcoinDevKit
import Foundation

/// Where an imported wallet's money is: the address scheme that has it, and the wallet's first address (which tells whether
/// it is one the app has already).
struct ImportMatch {
    let scheme: AddressScheme
    let firstAddress: String
}

/// Finds out how a recovery phrase from another wallet is used. Other wallets and hardware devices derive their addresses
/// in different ways (see `AddressScheme`), and a phrase only shows its money when read the way it was made, so every way
/// is looked at and the one with money (or at least history) is used. Looking only at the usual one would show a zero
/// balance, and look like the money was gone.
enum WalletImporter {
    /// The longest the network is waited on.
    private static let timeLimit = Duration.seconds(45)

    private struct Scan {
        let scheme: AddressScheme
        let firstAddress: String
        let sats: UInt64
        let hasHistory: Bool
    }

    /// Looks at every scheme at once, on the network, and returns the one to use: the one that holds the most, or else the one
    /// with history, or else the usual one (a wallet that has never been used). Throws an `ImportError`. `progress` is told how
    /// much is done (0 to 1) as each scheme has been looked at.
    static func findMatch(
        secret: WalletSecret,
        network: BitcoinNetwork,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> ImportMatch {
        let scans: [Scan]
        do {
            scans = try await withTimeLimit(timeLimit) {
                try await withThrowingTaskGroup(of: Scan.self) { group in
                    for scheme in AddressScheme.importOrder {
                        group.addTask { try await scan(secret: secret, network: network, scheme: scheme) }
                    }
                    var all: [Scan] = []
                    for try await scan in group {
                        all.append(scan)
                        progress(Double(all.count) / Double(AddressScheme.importOrder.count))
                    }
                    return all
                }
            }
        } catch let error as ImportError {
            throw error
        } catch {
            // Any scheme that couldn't be looked at leaves the answer unsure, and a wrong one shows an empty wallet.
            throw ImportError.unreachable
        }

        // The usual order breaks ties: `sorted` is by amount, then history, and `importOrder` is the order they came in.
        let ordered = AddressScheme.importOrder.compactMap { scheme in scans.first { $0.scheme == scheme } }
        let best = ordered.max { lhs, rhs in
            (lhs.sats, lhs.hasHistory ? 1 : 0) < (rhs.sats, rhs.hasHistory ? 1 : 0)
        } ?? ordered[0]
        return ImportMatch(scheme: best.scheme, firstAddress: best.firstAddress)
    }

    /// Looks at one scheme's receiving addresses only: a wallet with any history has used its first addresses, and change only
    /// ever follows a receive, so there is no need to look at both chains or go as far as a full sync. That is about a quarter of
    /// the requests, which matters: the public servers only allow so many an hour. The wallet is made properly, and fully synced,
    /// once the scheme is known.
    private static func scan(secret: WalletSecret, network: BitcoinNetwork, scheme: AddressScheme) async throws -> Scan {
        try await Task.detached { try scanBlocking(secret: secret, network: network, scheme: scheme) }.value
    }

    /// The first receiving address of the phrase read each way (`AddressScheme`), made on the phone: nothing is asked of the network.
    /// A wallet is told from another by its first address, so this says whether a phrase is one that is here already before any server
    /// is asked, which is quick, and costs none of the requests the public servers only allow so many of an hour.
    nonisolated static func firstAddresses(secret: WalletSecret, network: BitcoinNetwork) throws -> [AddressScheme: String] {
        try Dictionary(uniqueKeysWithValues: AddressScheme.importOrder.map {
            ($0, try openWallet(secret: secret, network: network, scheme: $0).firstAddress)
        })
    }

    /// The phrase read one way, as a wallet that is kept in memory only, and its first address.
    private nonisolated static func openWallet(
        secret: WalletSecret, network: BitcoinNetwork, scheme: AddressScheme
    ) throws -> (wallet: BitcoinDevKit.Wallet, firstAddress: String) {
        guard let mnemonic = try? Mnemonic.fromString(mnemonic: secret.phrase) else { throw ImportError.invalidPhrase }
        let key = DescriptorSecretKey(networkKind: network.bdkNetworkKind, mnemonic: mnemonic, password: secret.passphrase)
        let descriptor = scheme.descriptor(secretKey: key, keychain: .external, networkKind: network.bdkNetworkKind)
        guard let wallet = try? BitcoinDevKit.Wallet.createSingle(
            descriptor: descriptor, network: network.bdkNetwork, persister: try Persister.newInMemory()
        ) else { throw ImportError.failed }
        return (wallet, wallet.peekAddress(keychain: .external, index: 0).address.description)
    }

    private nonisolated static func scanBlocking(secret: WalletSecret, network: BitcoinNetwork, scheme: AddressScheme) throws -> Scan {
        let (wallet, firstAddress) = try openWallet(secret: secret, network: network, scheme: scheme)

        for url in ChainServers.ordered(for: network) {
            do {
                let update = try timeLimited(seconds: 20) {
                    try EsploraClient(url: url).fullScan(
                        request: try wallet.startFullScan().build(), stopGap: 10, parallelRequests: 2
                    )
                }
                try wallet.applyUpdate(update: update)
                ChainServers.reportSuccess(url)
                return Scan(
                    scheme: scheme,
                    firstAddress: firstAddress,
                    sats: wallet.balance().total.toSat(),
                    hasHistory: !wallet.transactions().isEmpty
                )
            } catch {
                ChainServers.reportFailure(url, error: error)
            }
        }
        throw ImportError.unreachable
    }
}

/// Runs `work`, and gives up on it with `ImportError.unreachable` once `limit` has passed. The work isn't stopped (what it waits
/// on, a slow server, can't be cancelled): it is just no longer waited for, and its result is dropped. A task group wouldn't do,
/// as it waits for all its children, the stuck one included.
private func withTimeLimit<T: Sendable>(_ limit: Duration, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
    let once = FirstCaller()
    return try await withCheckedThrowingContinuation { continuation in
        Task {
            do {
                let value = try await work()
                if once.claim() { continuation.resume(returning: value) }
            } catch {
                if once.claim() { continuation.resume(throwing: error) }
            }
        }
        Task {
            try? await Task.sleep(for: limit)
            if once.claim() { continuation.resume(throwing: ImportError.unreachable) }
        }
    }
}
