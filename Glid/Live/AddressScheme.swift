//
//  AddressScheme.swift
//  Glid
//

import BitcoinDevKit
import Foundation

/// How a wallet's addresses are derived from its recovery phrase. Wallets made here use `bip84`, but a phrase imported from
/// another wallet may hold its money under any of these, and only the right one shows it.
nonisolated enum AddressScheme: String, Codable, CaseIterable {
    /// Legacy addresses, starting with 1.
    case bip44
    /// Wrapped segwit addresses, starting with 3.
    case bip49
    /// Native segwit addresses, starting with bc1q. What new wallets use.
    case bip84
    /// Taproot addresses, starting with bc1p.
    case bip86

    /// The order imports look in: the most common first, so a tie goes to it.
    static let importOrder: [AddressScheme] = [.bip84, .bip49, .bip44, .bip86]

    func descriptor(secretKey: DescriptorSecretKey, keychain: KeychainKind, networkKind: NetworkKind) -> Descriptor {
        switch self {
        case .bip44: Descriptor.newBip44(secretKey: secretKey, keychainKind: keychain, networkKind: networkKind)
        case .bip49: Descriptor.newBip49(secretKey: secretKey, keychainKind: keychain, networkKind: networkKind)
        case .bip84: Descriptor.newBip84(secretKey: secretKey, keychainKind: keychain, networkKind: networkKind)
        case .bip86: Descriptor.newBip86(secretKey: secretKey, keychainKind: keychain, networkKind: networkKind)
        }
    }
}
