//
//  BackupServiceTests.swift
//  GlidTests
//

import Foundation
import Testing
@testable import Glid

/// Opening the older iCloud backups, one for each wallet (no longer made), and the backup of all the wallets: the secrets come back through
/// the real encryption, with a cheap key so each test takes no time.
@MainActor
struct BackupServiceTests {
    private static let cheap = BackupCrypto.KeySettings(opsLimit: 1, memLimit: 8_388_608)
    private static let password = "correct horse battery staple"
    private static let words = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"
    private static let phrase = RecoveryPhrase(words: words.split(separator: " ").map(String.init))

    /// An older backup as it was made: the wallet's secret as JSON, sealed with the password.
    private func older(
        passphrase: String? = nil,
        scheme: AddressScheme? = nil,
        appearance: WalletAppearance? = nil
    ) throws -> ICloudBackup {
        let contents = BackupService.OlderContents(phrase: Self.words, passphrase: passphrase, scheme: scheme)
        let payload = try BackupCrypto.seal(JSONEncoder().encode(contents), password: Self.password, settings: Self.cheap)
        return ICloudBackup(id: "id", name: "Savings", date: .now, payload: payload, appearance: appearance)
    }

    @Test func anOlderBackupOpensWithItsPassword() async throws {
        let opened = try await BackupService.open(try older(), password: Self.password)
        #expect(opened == RecoverySecret(phrase: Self.phrase, passphrase: nil))
    }

    /// Without the passphrase, the same words are a different wallet: it has to come back too.
    @Test func aPassphraseComesBackToo() async throws {
        let opened = try await BackupService.open(try older(passphrase: "my own passphrase"), password: Self.password)
        #expect(opened == RecoverySecret(phrase: Self.phrase, passphrase: "my own passphrase"))
    }

    /// So a restore needn't search the four ways a wallet can be read: it is kept, and a backup made before it was has none.
    @Test func theAddressTypeComesBackToo() async throws {
        #expect(try await BackupService.open(try older(scheme: .bip49), password: Self.password).scheme == .bip49)
        #expect(try await BackupService.open(try older(), password: Self.password).scheme == nil)
    }

    @Test func aWrongPasswordDoesNotOpenIt() async throws {
        let backup = try older()
        await #expect(throws: BackupCrypto.Failure.wrongPasswordOrDamaged) {
            try await BackupService.open(backup, password: "not the password")
        }
    }

    @Test func aBackupThatIsNotOneOfOursDoesNotOpen() async throws {
        let payload = try BackupCrypto.seal(Data("not json".utf8), password: Self.password, settings: Self.cheap)
        let backup = ICloudBackup(id: "id", name: "Savings", date: .now, payload: payload, appearance: nil)
        await #expect(throws: BackupCrypto.Failure.unsupported) {
            try await BackupService.open(backup, password: Self.password)
        }
    }

    // MARK: The backup of all the wallets

    private func contents() -> BackupContents {
        BackupContents(
            wallets: [
                BackupContents.Entry(
                    id: "a", name: "Savings", phrase: Self.words, passphrase: "pass", scheme: .bip86, themeID: "glow", variantID: "ember"
                )
            ],
            currencyCode: "GBP"
        )
    }

    @Test func theWalletsComeBackWithTheirNamesLooksAndAddressTypes() async throws {
        let key = try BackupCrypto.makeKey(password: Self.password, settings: Self.cheap)
        let sealed = try await BackupService.seal(contents(), key: key)
        let opened = try await BackupService.open(sealed, key: key)
        #expect(opened == contents())
        #expect(opened.wallets[0].secret == RecoverySecret(phrase: Self.phrase, passphrase: "pass", scheme: .bip86))
    }

    @Test func nothingReadableIsInTheBackupOfAllTheWallets() async throws {
        let key = try BackupCrypto.makeKey(password: Self.password, settings: Self.cheap)
        let sealed = try await BackupService.seal(contents(), key: key)
        for word in ["abandon", "Savings", "glow", "ember", "GBP", "pass"] {
            #expect(sealed.range(of: Data(word.utf8)) == nil)
        }
    }

    @Test func aBackupMadeByANewerVersionIsNotOpened() async throws {
        var newer = contents()
        newer.version = BackupContents.currentVersion + 1
        let key = try BackupCrypto.makeKey(password: Self.password, settings: Self.cheap)
        let sealed = try BackupCrypto.seal(JSONEncoder().encode(newer), key: key)
        await #expect(throws: BackupCrypto.Failure.unsupported) { try await BackupService.open(sealed, key: key) }
    }

    @Test func wordsThatAreNotAPhraseAreNotABackup() async throws {
        var wrong = contents()
        wrong.wallets[0] = BackupContents.Entry(
            id: "a", name: "Savings", phrase: "one two three", passphrase: nil, scheme: nil, themeID: "solid", variantID: "sky"
        )
        let key = try BackupCrypto.makeKey(password: Self.password, settings: Self.cheap)
        let sealed = try BackupCrypto.seal(JSONEncoder().encode(wrong), key: key)
        // Only the mock accepts any words (`DevSettings.acceptsAnyRecoveryPhrase`), which these tests don't depend on.
        if !(DevSettings.dataSource == .mock && DevSettings.acceptsAnyRecoveryPhrase) {
            await #expect(throws: BackupCrypto.Failure.notABackup) { try await BackupService.open(sealed, key: key) }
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
    func walletsBackup() async throws -> WalletsBackup? { throw error }
    func saveWalletsBackup(payload: Data, replacing revision: String?) async throws -> WalletsBackup { throw error }
    func deleteWalletsBackup() async throws { throw error }
    func delete(id: String) async throws { throw error }
}

/// A store that takes a long time to say whether it can be used.
private struct SlowStore: ICloudBackupStore {
    func checkAvailability() async throws { try await Task.sleep(for: .seconds(30)) }
    func backups() async throws -> [ICloudBackup] { [] }
    func walletsBackup() async throws -> WalletsBackup? { nil }
    func saveWalletsBackup(payload: Data, replacing revision: String?) async throws -> WalletsBackup { throw BackupStoreError.failed }
    func deleteWalletsBackup() async throws {}
    func delete(id: String) async throws {}
}
