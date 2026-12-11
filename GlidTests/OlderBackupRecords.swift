//
//  OlderBackupRecords.swift
//  GlidTests
//

import CloudKit
import Foundation
@testable import Glid

/// Records of the older iCloud backups (one for each wallet), which the app no longer makes but still reads: made here by hand, to check
/// they are read as they were written.
extension CloudKitBackupStore {
    static func makeRecord(
        id: String,
        walletName: String,
        payload: Data,
        date: Date,
        appearance: WalletAppearance? = nil,
        network: BitcoinNetwork = DevSettings.network
    ) -> CKRecord {
        let record = CKRecord(
            recordType: "Backup",
            recordID: CKRecord.ID(recordName: id, zoneID: CKRecordZone.ID(zoneName: "Backups", ownerName: CKCurrentUserDefaultName))
        )
        record["walletName"] = walletName as CKRecordValue
        record["network"] = network.rawValue as CKRecordValue
        if let appearance { set(appearance, on: record) }
        record["payload"] = payload as CKRecordValue
        record["createdAt"] = date as CKRecordValue
        record["formatVersion"] = 1 as CKRecordValue
        return record
    }

    static func set(_ appearance: WalletAppearance, on record: CKRecord) {
        record["themeID"] = appearance.themeID as CKRecordValue
        record["variantID"] = appearance.variantID as CKRecordValue
    }
}
