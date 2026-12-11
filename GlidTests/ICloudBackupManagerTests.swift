//
//  ICloudBackupManagerTests.swift
//  GlidTests
//

import Foundation
import Testing
@testable import Glid

/// The one iCloud backup: made, kept up to date by itself, and what it does with wallets removed. Through the real encryption (with a cheap
/// key) and a store and Keychain that keep everything in memory.
@MainActor
struct ICloudBackupManagerTests {
    private static let password = "correct horse battery staple"
    private static let words = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"

    /// The phone: wallets, and what the manager told them.
    private final class Phone {
        var wallets: [Wallet]
        var isApproved = true
        var isOffline = false
        var currency: String? = "GBP"
        var backedUpAt: [String: Date] = [:]

        init(_ names: [String]) {
            wallets = names.map { Phone.wallet($0) }
        }

        static func wallet(_ name: String) -> Wallet {
            Wallet(
                id: name.lowercased(), name: name, address: "address", theme: Theme.all[0], variant: Theme.all[0].variants[0],
                balanceUSD: 0, balanceBTC: 0, transactions: [], hasSynced: true
            )
        }

        var source: BackupSource {
            BackupSource(
                wallets: { self.wallets },
                secret: { _ in RecoverySecret(phrase: RecoveryPhrase(words: ICloudBackupManagerTests.words.split(separator: " ").map(String.init)), passphrase: nil, scheme: .bip84) },
                currencyCode: { self.currency },
                markBackedUp: { wallets, date in for wallet in wallets { self.backedUpAt[wallet.id] = date } },
                isApproved: { self.isApproved },
                isOffline: { self.isOffline }
            )
        }
    }

    private func defaults() -> UserDefaults {
        let name = "test.backup.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func manager(
        _ phone: Phone,
        store: ICloudBackupStore = MockICloudBackupStore(hasSamples: false),
        keeper: BackupKeyKeeping = MemoryBackupKeyKeeper()
    ) -> ICloudBackupManager {
        ICloudBackupManager(store: { store }, keeper: keeper, source: phone.source, defaults: defaults(), keySettings: .light)
    }

    @Test func aBackupHoldsEveryWalletAndTheCurrency() async throws {
        let phone = Phone(["Personal", "Savings"])
        let store = MockICloudBackupStore(hasSamples: false)
        let manager = manager(phone, store: store)
        try await manager.turnOn(password: Self.password)
        #expect(manager.isOn)
        let contents = try #require(try await manager.currentContents())
        #expect(contents.wallets.map(\.name) == ["Personal", "Savings"])
        #expect(contents.currencyCode == "GBP")
        #expect(phone.backedUpAt.count == 2)
    }

    @Test func nothingReadableIsInICloud() async throws {
        let phone = Phone(["Personal"])
        let store = MockICloudBackupStore(hasSamples: false)
        try await manager(phone, store: store).turnOn(password: Self.password)
        let payload = try #require(try await store.walletsBackup()?.payload)
        let text = String(decoding: payload, as: UTF8.self)
        #expect(!text.contains("Personal"))
        #expect(!text.contains("abandon"))
    }

    @Test func thePasswordItselfIsNotKept() async throws {
        let keeper = MemoryBackupKeyKeeper()
        try await manager(Phone(["Personal"]), keeper: keeper).turnOn(password: Self.password)
        let key = try #require(keeper.key())
        let kept = try JSONEncoder().encode(key)
        #expect(!String(decoding: kept, as: UTF8.self).contains(Self.password))
        #expect(!key.bytes.elementsEqual(Data(Self.password.utf8)))
    }

    @Test func theBackupIsOpenedByThePasswordOnAnotherPhone() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        try await manager(Phone(["Personal", "Savings"]), store: store).turnOn(password: Self.password)
        let other = manager(Phone([]), store: store)
        let opened = try #require(try await other.open(password: Self.password))
        #expect(opened.contents.wallets.map(\.name) == ["Personal", "Savings"])
        await #expect(throws: BackupCrypto.Failure.wrongPasswordOrDamaged) { _ = try await other.open(password: "another password") }
    }

    @Test func aNewWalletIsAddedWhenItIsSavedAndASavedKeyIsEnough() async throws {
        let phone = Phone(["Personal"])
        let manager = manager(phone)
        try await manager.turnOn(password: Self.password)
        phone.wallets.append(Phone.wallet("Travel"))
        manager.noteChange()
        await manager.saveIfPossible()
        #expect(!manager.hasUnsavedChanges)
        let names = try await manager.currentContents()?.wallets.map(\.name)
        #expect(names == ["Personal", "Travel"])
    }

    /// The password still opens the backup after the phone has updated it by itself, again and again, with the key it kept.
    @Test func thePasswordStillOpensTheBackupAfterUpdates() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let phone = Phone(["Personal"])
        let manager = manager(phone, store: store)
        try await manager.turnOn(password: Self.password)
        for name in ["Travel", "Family"] {
            phone.wallets.append(Phone.wallet(name))
            manager.noteChange()
            await manager.saveIfPossible()
        }
        try await manager.backUpNow()
        let opened = try #require(try await self.manager(Phone([]), store: store).open(password: Self.password))
        #expect(opened.contents.wallets.map(\.name) == ["Personal", "Travel", "Family"])
    }

    @Test func aChangeWhileLockedOrOfflineWaitsAndIsSavedLater() async throws {
        let phone = Phone(["Personal"])
        let manager = manager(phone)
        try await manager.turnOn(password: Self.password)
        phone.isApproved = false
        phone.wallets[0].name = "Renamed"
        manager.noteChange()
        await manager.saveIfPossible()
        #expect(manager.hasUnsavedChanges)
        phone.isApproved = true
        phone.isOffline = true
        await manager.saveIfPossible()
        #expect(manager.hasUnsavedChanges)
        phone.isOffline = false
        await manager.saveIfPossible()
        #expect(!manager.hasUnsavedChanges)
        #expect(try await manager.currentContents()?.wallets.first?.name == "Renamed")
    }

    @Test func aRemovedWalletStaysInTheBackupMarkedAsRemoved() async throws {
        let phone = Phone(["Personal", "Savings"])
        let manager = manager(phone)
        try await manager.turnOn(password: Self.password)
        phone.wallets.removeAll { $0.id == "savings" }
        manager.noteRemoved(walletID: "savings")
        await manager.saveIfPossible()
        let contents = try #require(try await manager.currentContents())
        #expect(contents.wallets.map(\.name) == ["Personal", "Savings"])
        #expect(contents.wallets.map(\.isRemoved) == [false, true])
        // And it is still there, marked, after other updates.
        manager.noteChange()
        await manager.saveIfPossible()
        #expect(try await manager.currentContents()?.wallets.last?.isRemoved == true)
    }

    @Test func aWalletBroughtBackIsNoLongerRemoved() async throws {
        let phone = Phone(["Personal", "Savings"])
        let manager = manager(phone)
        try await manager.turnOn(password: Self.password)
        phone.wallets.removeAll { $0.id == "savings" }
        manager.noteRemoved(walletID: "savings")
        await manager.saveIfPossible()
        phone.wallets.append(Phone.wallet("Savings"))
        manager.noteChange()
        await manager.saveIfPossible()
        #expect(try await manager.currentContents()?.wallets.map(\.isRemoved) == [false, false])
    }

    @Test func aRemovedWalletIsOnlyGoneFromTheBackupWhenThePersonDeletesIt() async throws {
        let phone = Phone(["Personal", "Savings"])
        let manager = manager(phone)
        try await manager.turnOn(password: Self.password)
        phone.wallets.removeAll { $0.id == "savings" }
        manager.noteRemoved(walletID: "savings")
        await manager.saveIfPossible()
        try await manager.deleteFromBackup(["savings"])
        #expect(try await manager.currentContents()?.wallets.map(\.name) == ["Personal"])
    }

    @Test func aWalletOnlyAnotherPhoneKnowsIsKept() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        try await manager(Phone(["Personal", "Savings"]), store: store).turnOn(password: Self.password)
        // This phone has opened the backup and only restored one wallet.
        let phone = Phone(["Personal"])
        let manager = manager(phone, store: store)
        let opened = try #require(try await manager.open(password: Self.password))
        try manager.continueBackup(with: opened.key)
        await manager.saveIfPossible()
        let contents = try #require(try await manager.currentContents())
        #expect(contents.wallets.map(\.name) == ["Personal", "Savings"])
        #expect(contents.wallets.map(\.isRemoved) == [false, false])
    }

    @Test func aBackupWithAnotherPasswordIsNeverWrittenOver() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        try await manager(Phone(["Personal"]), store: store).turnOn(password: Self.password)
        let other = manager(Phone(["Savings"]), store: store)
        await #expect(throws: BackupStoreError.otherPassword) { try await other.turnOn(password: "a different password") }
        #expect(!other.isOn)
    }

    @Test func theSamePasswordContinuesAnExistingBackup() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        try await manager(Phone(["Personal"]), store: store).turnOn(password: Self.password)
        let other = manager(Phone(["Savings"]), store: store)
        try await other.turnOn(password: Self.password)
        #expect(try await other.currentContents()?.wallets.map(\.name) == ["Savings", "Personal"])
    }

    @Test func aNewPasswordNeedsNoOldOneAndTheOldNoLongerOpens() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let phone = Phone(["Personal"])
        let manager = manager(phone, store: store)
        try await manager.turnOn(password: Self.password)
        try await manager.changePassword(to: "a brand new password")
        let reader = self.manager(Phone([]), store: store)
        #expect(try await reader.open(password: "a brand new password")?.contents.wallets.count == 1)
        await #expect(throws: BackupCrypto.Failure.wrongPasswordOrDamaged) { _ = try await reader.open(password: Self.password) }
        // And it still updates by itself.
        phone.wallets.append(Phone.wallet("Travel"))
        manager.noteChange()
        await manager.saveIfPossible()
        #expect(try await manager.currentContents()?.wallets.count == 2)
    }

    @Test func aBackupChangedElsewhereWithAnotherPasswordStopsTheUpdate() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let phone = Phone(["Personal"])
        let manager = manager(phone, store: store)
        try await manager.turnOn(password: Self.password)
        // Another phone replaces the backup with its own password.
        let other = self.manager(Phone(["Other"]), store: store, keeper: MemoryBackupKeyKeeper())
        let replacement = try BackupCrypto.makeKey(password: "another", settings: .light)
        let payload = try await BackupService.seal(BackupContents(wallets: [], currencyCode: nil), key: replacement)
        _ = try await store.saveWalletsBackup(payload: payload, replacing: try await store.walletsBackup()?.revision)
        _ = other
        manager.noteChange()
        await manager.saveIfPossible()
        #expect(manager.problem == .passwordChanged)
        #expect(manager.hasUnsavedChanges)
    }

    @Test func aBackupTurnedOffOnAnotherPhoneIsNotMadeAgain() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let keeper = MemoryBackupKeyKeeper()
        let phone = Phone(["Personal"])
        let manager = manager(phone, store: store, keeper: keeper)
        try await manager.turnOn(password: Self.password)
        // Another phone turns it off, which deletes the backup from iCloud.
        try await store.deleteWalletsBackup()
        phone.wallets.append(Phone.wallet("Travel"))
        manager.noteChange()
        await manager.saveIfPossible()
        // This phone lets it go too, and nothing is put back in iCloud.
        #expect(!manager.isOn)
        #expect(keeper.key() == nil)
        #expect(try await store.walletsBackup() == nil)
        #expect(!manager.hasUnsavedChanges)
    }

    @Test func openingThePageNoticesABackupTurnedOffOnAnotherPhone() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let manager = manager(Phone(["Personal"]), store: store)
        try await manager.turnOn(password: Self.password)
        try await store.deleteWalletsBackup()
        await manager.checkBackup()
        #expect(!manager.isOn)
    }

    @Test func turningItOffDeletesTheBackupAndTheKey() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let keeper = MemoryBackupKeyKeeper()
        let phone = Phone(["Personal"])
        let manager = manager(phone, store: store, keeper: keeper)
        try await manager.turnOn(password: Self.password)
        try await manager.turnOff()
        #expect(!manager.isOn)
        #expect(keeper.key() == nil)
        #expect(try await store.walletsBackup() == nil)
        #expect(phone.backedUpAt["personal"] == .some(nil))
    }

    @Test func withTheBackupOffNothingIsSaved() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let manager = manager(Phone(["Personal"]), store: store)
        manager.noteChange()
        await manager.saveIfPossible()
        #expect(try await store.walletsBackup() == nil)
    }
}

/// How the contents are updated: wallets on the phone first, the rest as they were, removed last.
struct BackupContentsTests {
    private func entry(_ id: String, removedAt: Date? = nil, name: String? = nil) -> BackupContents.Entry {
        BackupContents.Entry(
            id: id, name: name ?? id, phrase: "abandon", passphrase: nil, scheme: .bip84, themeID: "solid", variantID: "sky", removedAt: removedAt
        )
    }

    @Test func theWalletsOnThePhoneComeFirstAndTakeTheirNewNames() {
        let existing = BackupContents(wallets: [entry("a"), entry("b"), entry("c")], currencyCode: nil)
        let updated = BackupContents.updated(existing, local: [entry("b", name: "Bee"), entry("a")], currencyCode: "EUR")
        #expect(updated.wallets.map(\.name) == ["Bee", "a", "c"])
        #expect(updated.currencyCode == "EUR")
    }

    @Test func aWalletRemovedHereIsMarkedAndGoesLast() {
        let existing = BackupContents(wallets: [entry("a"), entry("b"), entry("c")], currencyCode: nil)
        let now = Date()
        let updated = BackupContents.updated(existing, local: [entry("c")], removedIDs: ["a"], currencyCode: nil, now: now)
        #expect(updated.wallets.map(\.id) == ["c", "b", "a"])
        #expect(updated.wallets.last?.removedAt == now)
        #expect(updated.wallets[1].removedAt == nil)
    }

    @Test func theDateARemovedWalletWasRemovedDoesNotMove() {
        let earlier = Date(timeIntervalSince1970: 1000)
        let existing = BackupContents(wallets: [entry("a", removedAt: earlier)], currencyCode: nil)
        let updated = BackupContents.updated(existing, local: [], removedIDs: ["a"], currencyCode: nil, now: .now)
        #expect(updated.wallets.first?.removedAt == earlier)
    }

    @Test func theCurrencyIsKeptWhenThePhoneHasNone() {
        let existing = BackupContents(wallets: [], currencyCode: "GBP")
        #expect(BackupContents.updated(existing, local: [], currencyCode: nil).currencyCode == "GBP")
    }
}

/// The key a password makes, kept to update a backup the password still opens.
struct BackupKeyTests {
    @Test func aSealedBackupIsOpenedByItsKeyAndByThePassword() throws {
        let key = try BackupCrypto.makeKey(password: "correct horse", settings: .light)
        let sealed = try BackupCrypto.seal(Data("hello".utf8), key: key)
        #expect(try BackupCrypto.open(sealed, key: key) == Data("hello".utf8))
        #expect(try BackupCrypto.open(sealed, password: "correct horse") == Data("hello".utf8))
        let again = try BackupCrypto.key(password: "correct horse", for: sealed)
        #expect(again == key)
    }

    @Test func eachSealingHasItsOwnNonceWithTheSameKey() throws {
        let key = try BackupCrypto.makeKey(password: "correct horse", settings: .light)
        let first = try BackupCrypto.seal(Data("hello".utf8), key: key)
        let second = try BackupCrypto.seal(Data("hello".utf8), key: key)
        #expect(first != second)
    }

    @Test func anotherKeyDoesNotOpenIt() throws {
        let key = try BackupCrypto.makeKey(password: "correct horse", settings: .light)
        let other = try BackupCrypto.makeKey(password: "correct horse", settings: .light)
        let sealed = try BackupCrypto.seal(Data("hello".utf8), key: key)
        // The same password with another salt is another key.
        #expect(throws: BackupCrypto.Failure.wrongPasswordOrDamaged) { _ = try BackupCrypto.open(sealed, key: other) }
    }

    @Test func aChangedBackupIsRefused() throws {
        let key = try BackupCrypto.makeKey(password: "correct horse", settings: .light)
        var sealed = try BackupCrypto.seal(Data("hello".utf8), key: key)
        sealed[sealed.count - 1] ^= 1
        #expect(throws: BackupCrypto.Failure.wrongPasswordOrDamaged) { _ = try BackupCrypto.open(sealed, key: key) }
    }
}
