//
//  WalletAppearanceTests.swift
//  GlidTests
//

import Foundation
import Testing
@testable import Glid

/// The wallet's look and name kept with its iCloud backup: how ids are read back, and how a changed look or name reaches the backup.
@MainActor
struct WalletAppearanceTests {
    private func wallet(backupRecordID: String? = "record") -> Wallet {
        let wallet = Wallet(
            id: "w", name: "Test", address: "address", theme: Theme.all[0], variant: Theme.all[0].variants[0],
            balanceUSD: 0, balanceBTC: 0, transactions: []
        )
        wallet.backupRecordID = backupRecordID
        return wallet
    }

    @Test func theIdsOfAThemeAndVariantComeBackAsThem() throws {
        for theme in Theme.all {
            for variant in theme.variants {
                let look = WalletAppearance(themeID: theme.id, variantID: variant.id).resolved
                #expect(look.theme.id == theme.id && look.variant.id == variant.id)
            }
        }
    }

    @Test func anIdThisVersionDoesNotKnowGivesTheUsualLook() {
        let unknownTheme = WalletAppearance(themeID: "a-theme-from-the-future", variantID: "ember").resolved
        #expect(unknownTheme.theme.id == WalletAppearance.newWallet.themeID)
        #expect(unknownTheme.variant.id == WalletAppearance.newWallet.variantID)

        // A known theme with a variant it doesn't have gets its first.
        let theme = Theme.all[0]
        let unknownVariant = WalletAppearance(themeID: theme.id, variantID: "a-variant-from-the-future").resolved
        #expect(unknownVariant.theme.id == theme.id && unknownVariant.variant.id == theme.variants[0].id)
    }

    @Test func aNewWalletLooksTheWayANewWalletDoes() {
        let look = WalletAppearance.newWallet.resolved
        #expect(look.theme.id == Theme.color.id && look.variant.id == ThemeVariant.sky.id)
    }

    @Test func aChangedLookIsToldToTheBackupAndThenForgotten() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let saved = try await store.save(walletName: "Test", payload: Data([1]), appearance: .newWallet)
        let wallet = wallet(backupRecordID: saved.id)
        wallet.theme = Theme.all[Theme.all.count - 1]
        wallet.variant = wallet.theme.variants[0]
        wallet.backupAppearanceIsStale = true

        await WalletStore(repository: MockWalletRepository()).syncBackupDetails(of: wallet, in: store)
        #expect(try await store.backups().first?.appearance == WalletAppearance(of: wallet))
        #expect(!wallet.backupAppearanceIsStale)
    }

    @Test func aRenamedWalletIsToldToTheBackupToo() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let saved = try await store.save(walletName: "Old name", payload: Data([1]), appearance: .newWallet)
        let wallet = wallet(backupRecordID: saved.id)
        wallet.name = "One"
        wallet.backupAppearanceIsStale = true

        await WalletStore(repository: MockWalletRepository()).syncBackupDetails(of: wallet, in: store)
        let now = try #require(try await store.backups().first)
        #expect(now.name == "One")
        #expect(now.payload == Data([1]))
        #expect(!wallet.backupAppearanceIsStale)
    }

    @Test func aBackupThatCantBeReachedIsToldAgainLater() async {
        let wallet = wallet()
        wallet.backupAppearanceIsStale = true
        await WalletStore(repository: MockWalletRepository()).syncBackupDetails(of: wallet, in: UnreachableStore())
        #expect(wallet.backupAppearanceIsStale)
    }

    @Test func aWalletWithNothingToTellIsLeftAlone() async {
        let wallet = wallet()
        // Not stale, and one with no backup at all: neither asks the store anything (this one would fail if it did).
        await WalletStore(repository: MockWalletRepository()).syncBackupDetails(of: wallet, in: UnreachableStore())
        #expect(!wallet.backupAppearanceIsStale)
        let noBackup = self.wallet(backupRecordID: nil)
        noBackup.backupAppearanceIsStale = true
        await WalletStore(repository: MockWalletRepository()).syncBackupDetails(of: noBackup, in: UnreachableStore())
        #expect(noBackup.backupAppearanceIsStale)
    }
}

/// A store that can't be reached.
private struct UnreachableStore: ICloudBackupStore {
    func checkAvailability() async throws { throw BackupStoreError.offline }
    func backups() async throws -> [ICloudBackup] { throw BackupStoreError.offline }
    func save(walletName: String, payload: Data, appearance: WalletAppearance?) async throws -> ICloudBackup { throw BackupStoreError.offline }
    func updateDetails(id: String, walletName: String, appearance: WalletAppearance) async throws { throw BackupStoreError.offline }
    func delete(id: String) async throws { throw BackupStoreError.offline }
}
