//
//  BackupServiceTests.swift
//  GlidTests
//

import Foundation
import Testing
@testable import Glid

/// Checks that a wallet's secret goes into an iCloud backup and comes out of it, through the real encryption and a store that keeps it in
/// memory, with a cheap key so each test takes no time.
@MainActor
struct BackupServiceTests {
    private static let cheap = BackupCrypto.KeySettings(opsLimit: 1, memLimit: 8_388_608)
    private static let password = "correct horse battery staple"
    private static let phrase = RecoveryPhrase(
        words: "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about".split(separator: " ").map(String.init)
    )

    private func make(
        _ secret: RecoverySecret? = nil,
        in store: ICloudBackupStore,
        appearance: WalletAppearance? = nil,
        replacing previousID: String? = nil
    ) async throws -> ICloudBackup {
        try await BackupService.make(
            secret ?? RecoverySecret(phrase: Self.phrase, passphrase: nil), walletName: "Savings", appearance: appearance,
            password: Self.password, replacing: previousID, store: store, settings: Self.cheap
        )
    }

    @Test func aSecretGoesIntoABackupAndComesBackOut() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let backup = try await make(in: store)
        #expect(backup.name == "Savings")
        let opened = try await BackupService.open(backup, password: Self.password)
        #expect(opened == RecoverySecret(phrase: Self.phrase, passphrase: nil))
    }

    /// Without the passphrase, the same words are a different wallet: it has to come back too.
    @Test func aPassphraseComesBackToo() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let secret = RecoverySecret(phrase: Self.phrase, passphrase: "my own passphrase")
        let backup = try await make(secret, in: store)
        #expect(try await BackupService.open(backup, password: Self.password) == secret)
    }

    /// So a restore needn't search the four ways a wallet can be read: it is kept, and a backup made before it was has none.
    @Test func theAddressTypeComesBackToo() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let secret = RecoverySecret(phrase: Self.phrase, passphrase: nil, scheme: .bip49)
        let backup = try await make(secret, in: store)
        #expect(try await BackupService.open(backup, password: Self.password).scheme == .bip49)

        let older = try await make(in: store)
        #expect(try await BackupService.open(older, password: Self.password).scheme == nil)
    }

    /// The wallet's look is kept beside its name, in the clear, and not inside what is encrypted.
    @Test func theLookIsKeptBesideTheNameAndNotInTheEncryptedPart() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let look = WalletAppearance(themeID: "glow", variantID: "ember")
        let backup = try await make(in: store, appearance: look)
        #expect(backup.appearance == look)
        #expect(try await store.backups().first?.appearance == look)
        let payload = try #require(backup.payload)
        #expect(payload.range(of: Data("glow".utf8)) == nil && payload.range(of: Data("ember".utf8)) == nil)

        // A backup made without one has none, which restores as a new wallet looks.
        #expect(try await make(in: store).appearance == nil)
    }

    @Test func theBackupHoldsNoReadableWords() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let backup = try await make(in: store)
        let payload = try #require(backup.payload)
        #expect(payload.range(of: Data("abandon".utf8)) == nil)
    }

    @Test func aWrongPasswordDoesNotOpenIt() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let backup = try await make(in: store)
        await #expect(throws: BackupCrypto.Failure.wrongPasswordOrDamaged) {
            try await BackupService.open(backup, password: "not the password")
        }
    }

    @Test func aSampleHasNothingToOpen() async throws {
        await #expect(throws: BackupCrypto.Failure.notABackup) {
            try await BackupService.open(ICloudBackup.samples[0], password: Self.password)
        }
    }

    @Test func aNewBackupTakesTheOldOnesPlaceInTheList() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let first = try await make(in: store)
        let second = try await make(in: store, replacing: first.id)
        let backups = try await store.backups()
        #expect(backups.map(\.id) == [second.id])
    }

    @Test func aFirstBackupHasNothingToReplace() async throws {
        let store = MockICloudBackupStore(hasSamples: true)
        _ = try await make(in: store)
        #expect(try await store.backups().count == ICloudBackup.samples.count + 1)
    }

    @Test func aFailureComesOutAsOneWithWordsForThePerson() async throws {
        await #expect(throws: BackupStoreError.offline) {
            try await BackupService.make(
                RecoverySecret(phrase: Self.phrase, passphrase: nil), walletName: "Savings", appearance: nil, password: Self.password,
                store: FailingStore(error: .offline), settings: Self.cheap
            )
        }
    }
}

@MainActor
struct ICloudBackupProblemTests {
    @Test func iCloudThatCanBeUsedHasNoProblem() async {
        #expect(await ICloudBackups.problem(with: MockICloudBackupStore(hasSamples: false)) == nil)
    }

    @Test func aProblemWithTheAccountIsFoundBeforeAnythingIsAsked() async {
        #expect(await ICloudBackups.problem(with: FailingStore(error: .noAccount)) == .noAccount)
        #expect(await ICloudBackups.problem(with: FailingStore(error: .restricted)) == .restricted)
    }

    /// Slow to answer is no reason to hold up the screen: the backup itself finds out.
    @Test func aSlowAnswerIsNotWaitedFor() async {
        let clock = ContinuousClock()
        var problem: BackupStoreError?
        let took = await clock.measure {
            problem = await ICloudBackups.problem(with: SlowStore(), limit: .milliseconds(100))
        }
        #expect(problem == nil)
        #expect(took < .seconds(2))
    }

    @Test func theAccountIsNotAskedWhenOnlyTheConnectionIsLookedAt() async {
        #expect(await ICloudBackups.problem(with: FailingStore(error: .noAccount), checkingAccount: false) == nil)
    }
}

/// A store that can't do anything, for the way a failure comes out.
private struct FailingStore: ICloudBackupStore {
    let error: BackupStoreError
    func checkAvailability() async throws { throw error }
    func backups() async throws -> [ICloudBackup] { throw error }
    func save(walletName: String, payload: Data, appearance: WalletAppearance?) async throws -> ICloudBackup { throw error }
    func updateDetails(id: String, walletName: String, appearance: WalletAppearance) async throws { throw error }
    func delete(id: String) async throws { throw error }
}

/// A store that takes a long time to say whether it can be used.
private struct SlowStore: ICloudBackupStore {
    func checkAvailability() async throws { try await Task.sleep(for: .seconds(30)) }
    func backups() async throws -> [ICloudBackup] { [] }
    func save(walletName: String, payload: Data, appearance: WalletAppearance?) async throws -> ICloudBackup { throw BackupStoreError.failed }
    func updateDetails(id: String, walletName: String, appearance: WalletAppearance) async throws {}
    func delete(id: String) async throws {}
}
