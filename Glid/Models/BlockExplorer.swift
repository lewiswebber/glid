//
//  BlockExplorer.swift
//  Glid
//

import Foundation

/// Where a transaction or a wallet's address is looked at on a public block explorer (mempool.space), on the network the wallets
/// are on. The mock's are shown on the real network, as its made-up addresses are.
enum BlockExplorer {
    private static var baseURL: String {
        DevSettings.dataSource == .live && DevSettings.network == .signet
            ? "https://mempool.space/signet"
            : "https://mempool.space"
    }

    static func transactionURL(_ txid: String) -> URL? { URL(string: "\(baseURL)/tx/\(txid)") }

    static func addressURL(_ address: String) -> URL? { URL(string: "\(baseURL)/address/\(address)") }
}
