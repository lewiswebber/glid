//
//  WalletRecord.swift
//  Glid
//

import Foundation

/// What is saved about a wallet apart from its keys: enough to find its keys and to draw it. Its balance and
/// transactions are not here, they come from the chain (and BDK keeps its own copy of them).
struct WalletRecord: Codable, Identifiable {
    let id: String
    var name: String
    /// The theme and variant, by their ids (an unknown theme id decodes as the first theme).
    var themeID: String
    var variantID: String
    let network: BitcoinNetwork
    /// How its addresses are derived. Records saved before imports existed have none, and are `bip84`.
    let scheme: AddressScheme
    let createdAt: Date
    /// Its latest iCloud backup, if it has one (`Wallet.backupDate`): when it was made, and its record. Records saved before backups
    /// were kept have none.
    var backupDate: Date?
    var backupRecordID: String?
    /// Whether the backup's record still has to be told of a new theme or variant (`Wallet.backupAppearanceIsStale`).
    var backupAppearanceIsStale = false
    /// Whether the person is reminded to back the wallet up when money arrives (`Wallet.remindsToBackUp`), and when they last were.
    /// Records saved before the reminder have it on and no date.
    var remindsToBackUp = true
    var lastBackupReminder: Date?

    init(id: String, name: String, themeID: String, variantID: String, network: BitcoinNetwork, scheme: AddressScheme, createdAt: Date) {
        self.id = id
        self.name = name
        self.themeID = themeID
        self.variantID = variantID
        self.network = network
        self.scheme = scheme
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        themeID = try container.decode(String.self, forKey: .themeID)
        variantID = try container.decode(String.self, forKey: .variantID)
        network = try container.decode(BitcoinNetwork.self, forKey: .network)
        scheme = try container.decodeIfPresent(AddressScheme.self, forKey: .scheme) ?? .bip84
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        backupDate = try container.decodeIfPresent(Date.self, forKey: .backupDate)
        backupRecordID = try container.decodeIfPresent(String.self, forKey: .backupRecordID)
        backupAppearanceIsStale = try container.decodeIfPresent(Bool.self, forKey: .backupAppearanceIsStale) ?? false
        remindsToBackUp = try container.decodeIfPresent(Bool.self, forKey: .remindsToBackUp) ?? true
        lastBackupReminder = try container.decodeIfPresent(Date.self, forKey: .lastBackupReminder)
    }
}

/// The file the wallet records are saved in. It carries a version, so a later change to the records can migrate the
/// file one step at a time instead of breaking it.
struct WalletRecordsFile: Codable {
    static let currentVersion = 1

    var schemaVersion = Self.currentVersion
    /// In display order.
    var wallets: [WalletRecord]
}
