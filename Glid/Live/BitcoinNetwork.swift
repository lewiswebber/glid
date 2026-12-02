//
//  BitcoinNetwork.swift
//  Glid
//

import BitcoinDevKit
import Foundation

/// Which Bitcoin network a wallet is on. Signet has coins with no value, to test with. A wallet stays on the network it
/// was made on.
nonisolated enum BitcoinNetwork: String, Codable {
    case bitcoin
    case signet

    /// What is added to the names of this network's data (the Keychain service, the storage folder) to keep it apart from the others'. Empty
    /// for signet, which was the only network when the names were first chosen, so the wallets already made there are found; mainnet has
    /// names of its own, so a wallet is never looked for or written to in the other network's data.
    var storageSuffix: String {
        switch self {
        case .bitcoin: "mainnet"
        case .signet: ""
        }
    }

    /// `name` with this network's suffix joined on by `separator`, or as it is for signet: how each kind of data gets its name for the network.
    func storageName(_ name: String, joinedBy separator: String) -> String {
        storageSuffix.isEmpty ? name : name + separator + storageSuffix
    }

    var bdkNetwork: Network {
        switch self {
        case .bitcoin: .bitcoin
        case .signet: .signet
        }
    }

    var bdkNetworkKind: NetworkKind {
        switch self {
        case .bitcoin: .main
        case .signet: .test
        }
    }

    /// The Esplora servers that answer for this network, the first one tried first (see `ChainServers`). On signet Blockstream
    /// goes first: measured with the chain library, a full scan took 9 seconds there and over a minute on mempool.space's signet.
    var esploraURLs: [String] {
        switch self {
        case .bitcoin: ["https://mempool.space/api", "https://blockstream.info/api"]
        case .signet: ["https://blockstream.info/signet/api", "https://mempool.space/signet/api"]
        }
    }
}
