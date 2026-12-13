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
    /// The longest the network is waited on, all four ways of reading the phrase together.
    private static let timeLimit = Duration.seconds(150)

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

    /// How many receiving addresses are looked at, at most, for one scheme. A phrase that has used more than this is still known
    /// by the first ones, and its full history is loaded by the normal sync once the scheme is chosen.
    private static let maxAddresses = 200
    /// The same gap the wallet's own scan uses: this many unused addresses in a row after the last used one end the search.
    private nonisolated static let stopGap = 10
    /// How many addresses are asked about at once, and the longest one server is given for one scheme, and for one request.
    private nonisolated static let batchSize = 4
    private static let serverTimeLimit = Duration.seconds(60)
    private nonisolated static let requestTimeLimit: TimeInterval = 15

    /// Looks at one scheme's receiving addresses only, and only asks each server what each address has had (its totals), not
    /// its history: a wallet with any history has used its first addresses, and change only ever follows a receive. The library's
    /// full scan also fetched every transaction one by one, which took over a minute for a wallet of about 95 transactions on the
    /// public servers (2026-12-13: the addresses took 8 seconds, then nothing finished). The wallet is made properly, and fully
    /// synced, once the scheme is known.
    private static func scan(secret: WalletSecret, network: BitcoinNetwork, scheme: AddressScheme) async throws -> Scan {
        let (wallet, firstAddress) = try openWallet(secret: secret, network: network, scheme: scheme)
        let addresses = (0..<UInt32(maxAddresses)).map { wallet.peekAddress(keychain: .external, index: $0).address.description }

        for url in ChainServers.ordered(for: network) {
            do {
                let found = try await withTimeLimit(serverTimeLimit) { try await usage(ofAddresses: addresses, on: url) }
                ChainServers.reportSuccess(url)
                return Scan(scheme: scheme, firstAddress: firstAddress, sats: found.sats, hasHistory: found.hasHistory)
            } catch {
                ChainServers.reportFailure(url, error: error)
            }
        }
        throw ImportError.unreachable
    }

    /// What a server says the receiving `addresses` hold and have had, asked a few at a time, in order, until `stopGap` unused ones
    /// follow the last used one.
    private nonisolated static func usage(ofAddresses addresses: [String], on url: String) async throws -> (sats: UInt64, hasHistory: Bool) {
        var sats: UInt64 = 0
        var lastUsed = -1
        var next = 0
        while next < addresses.count, next - (lastUsed + 1) < stopGap {
            let batch = Array(next..<min(next + batchSize, addresses.count))
            let results = try await withThrowingTaskGroup(of: (Int, AddressUsage).self) { group in
                for index in batch {
                    group.addTask { (index, try await AddressUsage.fetch(addresses[index], from: url, timeLimit: requestTimeLimit)) }
                }
                var all: [Int: AddressUsage] = [:]
                for try await (index, usage) in group { all[index] = usage }
                return all
            }
            for index in batch {
                guard let usage = results[index] else { continue }
                sats += usage.sats
                if usage.isUsed { lastUsed = index }
            }
            next += batch.count
        }
        return (sats, lastUsed >= 0)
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

/// What a server (Esplora's `/address/<address>`) says one address has had: money in and out, confirmed and still waiting.
nonisolated struct AddressUsage: Equatable {
    /// What it holds now, confirmed and waiting together.
    let sats: UInt64
    /// Whether it has ever been in a payment.
    let isUsed: Bool

    private nonisolated struct Response: Decodable {
        nonisolated struct Stats: Decodable {
            let funded_txo_sum: Int64
            let spent_txo_sum: Int64
            let tx_count: Int
        }
        let chain_stats: Stats
        let mempool_stats: Stats
    }

    init(sats: UInt64, isUsed: Bool) {
        self.sats = sats
        self.isUsed = isUsed
    }

    /// Reads the server's answer; nil when it isn't one.
    init?(json: Data) {
        guard let response = try? JSONDecoder().decode(Response.self, from: json) else { return nil }
        let stats = [response.chain_stats, response.mempool_stats]
        let held = stats.reduce(Int64(0)) { $0 + $1.funded_txo_sum - $1.spent_txo_sum }
        self.init(sats: UInt64(max(held, 0)), isUsed: stats.contains { $0.tx_count > 0 })
    }

    /// Asks `server` (a base URL ending in `/api`) about `address`. A status that isn't 200 throws `HTTPStatusError`, so a busy server
    /// (429, 503) is told apart from a slow one.
    nonisolated static func fetch(_ address: String, from server: String, timeLimit: TimeInterval) async throws -> AddressUsage {
        guard let url = URL(string: "\(server)/address/\(address)") else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeLimit
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard http.statusCode == 200 else { throw HTTPStatusError(status: http.statusCode) }
        guard let usage = AddressUsage(json: data) else { throw URLError(.cannotParseResponse) }
        return usage
    }
}
