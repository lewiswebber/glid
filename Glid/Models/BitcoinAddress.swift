//
//  BitcoinAddress.swift
//  Glid
//
//  Created by Lewis Webber on 29/10/2026.
//

import BitcoinDevKit
import Foundation

/// Helpers for the text a Bitcoin address arrives as: typed, pasted, or scanned from a QR code.
enum BitcoinAddress {
    private static let base58 = Set("123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz")
    private static let bech32 = Set("qpzry9x8gf2tvdw0s3jn54khce6mua7l")

    /// The address in `text`: trimmed, and with a `bitcoin:` payment link's prefix and `?amount=…` query removed.
    static func extract(from text: String) -> String {
        var address = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if address.lowercased().hasPrefix("bitcoin:") {
            address.removeFirst("bitcoin:".count)
        }
        if let query = address.firstIndex(of: "?") {
            address = String(address[..<query])
        }
        return address
    }

    /// Whether `text` is an address this app can send to. A real wallet checks it fully (checksum and network) with BDK, so
    /// a mistyped address, or one from another network, is refused. The mock only checks the shape (see `looksValid`).
    static func isValid(_ text: String) -> Bool {
        guard DevSettings.dataSource == .live else { return looksValid(text) }
        return (try? Address(address: extract(from: text), network: DevSettings.network.bdkNetwork)) != nil
    }

    /// Whether `text` has the shape of a mainnet address, by length and characters. It doesn't check the
    /// checksum, so it only says the field is filled with something that looks like an address.
    static func looksValid(_ text: String) -> Bool {
        let address = extract(from: text)

        // Legacy (1…) and script-hash (3…) addresses.
        if address.hasPrefix("1") || address.hasPrefix("3") {
            return (26...35).contains(address.count) && address.allSatisfy(base58.contains)
        }

        // Native SegWit and Taproot (bc1…). QR codes often carry these in capitals, which is also valid.
        let lowercased = address.lowercased()
        if lowercased.hasPrefix("bc1"), address == address.lowercased() || address == address.uppercased() {
            return (42...62).contains(address.count) && lowercased.dropFirst(3).allSatisfy(bech32.contains)
        }

        return false
    }
}
