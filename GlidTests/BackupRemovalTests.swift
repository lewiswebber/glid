//
//  BackupRemovalTests.swift
//  GlidTests
//

import Foundation
import Testing
@testable import Glid

/// Removing an iCloud backup: what the wallet that had it knows afterwards, and that the backup is gone from the store.
@MainActor
struct BackupRemovalTests {
    private func wallet(backupRecordID: String?) -> Wallet {
        let wallet = Wallet(
            id: "w", name: "Test", address: "address", theme: Theme.all[0], variant: Theme.all[0].variants[0],
            balanceUSD: 0, balanceBTC: 0, transactions: []
        )
        wallet.backupRecordID = backupRecordID
        wallet.backupDate = backupRecordID == nil ? nil : .now
        wallet.backupAppearanceIsStale = true
        return wallet
    }

    @Test func aWalletWhoseBackupWasRemovedIsNotBackedUpAgain() {
        let wallet = wallet(backupRecordID: "record")
        WalletStore(repository: MockWalletRepository()).forgetBackup(of: wallet)
        #expect(wallet.backupDate == nil)
        #expect(wallet.backupRecordID == nil)
        #expect(!wallet.backupAppearanceIsStale)
        // With no backup it is due a reminder again, as a wallet that never had one is.
        #expect(wallet.remindsToBackUp)
    }

    @Test func aRemovedBackupIsGoneFromTheListAndOthersStay() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let first = try await store.save(walletName: "One", payload: Data([1]), appearance: nil)
        let second = try await store.save(walletName: "Two", payload: Data([2]), appearance: nil)
        try await store.delete(id: first.id)
        #expect(try await store.backups().map(\.id) == [second.id])
    }
}
