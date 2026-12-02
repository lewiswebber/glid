//
//  RemoveWalletTests.swift
//  GlidTests
//

import Foundation
import Testing
@testable import Glid

/// Taking a wallet out of the store, with the mock's sample wallets (nothing real is touched).
@MainActor
struct RemoveWalletTests {
    @Test func aRemovedWalletIsGoneFromTheStore() throws {
        let store = WalletStore(repository: MockWalletRepository())
        let wallet = try #require(store.wallets.first)
        let before = store.wallets.count
        try store.removeWallet(wallet)
        #expect(store.wallets.count == before - 1)
        #expect(!store.wallets.contains { $0.id == wallet.id })
    }

    @Test func theOthersStayInTheirOrder() throws {
        let store = WalletStore(repository: MockWalletRepository())
        let ids = store.wallets.map(\.id)
        try store.removeWallet(store.wallets[1])
        #expect(store.wallets.map(\.id) == [ids[0]] + ids.dropFirst(2))
    }

    @Test func removingEveryWalletLeavesNoneAndAddingOneBringsTheSamplesBack() throws {
        let store = WalletStore(repository: MockWalletRepository())
        for wallet in store.wallets { try store.removeWallet(wallet) }
        #expect(store.wallets.isEmpty)
        // The mock makes no wallet of its own, so its samples stand in.
        try store.addWallet(name: "New", phrase: RecoveryPhrase.placeholder)
        #expect(!store.wallets.isEmpty)
    }

    @Test func theBackupRowSaysWhetherThereIsABackup() throws {
        let store = WalletStore(repository: MockWalletRepository())
        let wallet = try #require(store.wallets.first)
        wallet.backupDate = nil
        #expect(wallet.backupSummary == "Not backed up")
        wallet.backupDate = .now
        #expect(wallet.backupSummary.hasPrefix("Last Backup: "))
    }
}
