//
//  ICloudBackupStoreTests.swift
//  GlidTests
//

import CloudKit
import Foundation
import Testing
@testable import Glid

/// Checks what can be checked of the iCloud backup storage without an iCloud account: what CloudKit's errors and an unusable account come
/// to for the person, how a backup is kept in a record and read back, and the in-memory store the mock uses. That a record really reaches
/// iCloud and comes back is for a phone signed in to iCloud.
struct BackupStoreErrorTests {
    @Test(arguments: [
        (CKError.Code.networkUnavailable, BackupStoreError.offline),
        (.networkFailure, .offline),
        (.notAuthenticated, .noAccount),
        (.managedAccountRestricted, .restricted),
        (.accountTemporarilyUnavailable, .temporarilyUnavailable),
        (.quotaExceeded, .storageFull),
        (.serviceUnavailable, .busy),
        (.requestRateLimited, .busy),
        (.zoneBusy, .busy),
        (.internalError, .failed),
        (.permissionFailure, .failed)
    ])
    func cloudKitErrorsBecomeWordsForThePerson(code: CKError.Code, expected: BackupStoreError) {
        #expect(BackupStoreError(CKError(code)) == expected)
    }

    @Test func aFailureInABatchIsWhatWentWrongInIt() {
        let inner = CKError(.quotaExceeded)
        let batch = CKError(.partialFailure, userInfo: [CKPartialErrorsByItemIDKey: ["one": inner]])
        #expect(BackupStoreError(batch) == .storageFull)
    }

    @Test func noNetworkIsOffline() {
        #expect(BackupStoreError(URLError(.notConnectedToInternet)) == .offline)
        #expect(BackupStoreError(URLError(.networkConnectionLost)) == .offline)
    }

    @Test func anythingElseIsAFailure() {
        #expect(BackupStoreError(CocoaError(.fileReadUnknown)) == .failed)
    }

    @Test func oneOfOursStaysAsItIs() {
        #expect(BackupStoreError(BackupStoreError.storageFull) == .storageFull)
    }

    @Test func anAccountThatCantBeUsedSaysWhy() {
        #expect(BackupStoreError(accountStatus: .available) == nil)
        #expect(BackupStoreError(accountStatus: .noAccount) == .noAccount)
        #expect(BackupStoreError(accountStatus: .restricted) == .restricted)
        #expect(BackupStoreError(accountStatus: .temporarilyUnavailable) == .temporarilyUnavailable)
        #expect(BackupStoreError(accountStatus: .couldNotDetermine) == .temporarilyUnavailable)
    }

    @Test func aMissingZoneOrRecordIsRecognised() {
        #expect(BackupStoreError.isMissingZone(CKError(.zoneNotFound)))
        let batch = CKError(.partialFailure, userInfo: [CKPartialErrorsByItemIDKey: ["one": CKError(.zoneNotFound)]])
        #expect(BackupStoreError.isMissingZone(batch))
        #expect(!BackupStoreError.isMissingZone(CKError(.networkUnavailable)))
        #expect(BackupStoreError.isMissingRecord(CKError(.unknownItem)))
        #expect(!BackupStoreError.isMissingRecord(CKError(.zoneNotFound)))
    }

    /// Plain words: each is said differently, and none is a code or a name from the framework.
    @Test func everyMessageIsInPlainWords() {
        let all: [BackupStoreError] = [.noAccount, .restricted, .temporarilyUnavailable, .offline, .storageFull, .busy, .failed]
        #expect(Set(all.map(\.message)).count == all.count)
        for error in all {
            #expect(!error.message.isEmpty)
            #expect(!error.message.contains("CloudKit") && !error.message.contains("CK"))
        }
    }
}

@MainActor
struct CloudKitBackupRecordTests {
    private static let date = Date(timeIntervalSince1970: 1_800_000_000)
    private static let payload = Data(0..<60)

    @Test func aBackupIsKeptInARecordAndReadBack() throws {
        let record = CloudKitBackupStore.makeRecord(id: "abc", walletName: "Savings", payload: Self.payload, date: Self.date)
        let backup = try #require(CloudKitBackupStore.backup(from: record))
        #expect(backup == ICloudBackup(id: "abc", name: "Savings", date: Self.date, payload: Self.payload))
    }

    /// The whole way: a secret is encrypted, kept in a record, read back from it, and opened with the password.
    @Test func anEncryptedSecretComesBackFromARecordAndOpens() throws {
        let secret = Data("abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about".utf8)
        let cheap = BackupCrypto.KeySettings(opsLimit: 1, memLimit: 8_388_608)
        let sealed = try BackupCrypto.seal(secret, password: "correct horse battery staple", settings: cheap)

        let record = CloudKitBackupStore.makeRecord(id: "id", walletName: "Savings", payload: sealed, date: Self.date)
        let backup = try #require(CloudKitBackupStore.backup(from: record))
        #expect(try BackupCrypto.open(backup.payload, password: "correct horse battery staple") == secret)
    }

    @Test func theRecordHasNothingButTheNameTheLookThePayloadAndTheDates() {
        let record = CloudKitBackupStore.makeRecord(
            id: "abc", walletName: "Savings", payload: Self.payload, date: Self.date,
            appearance: WalletAppearance(themeID: "glow", variantID: "ember")
        )
        #expect(Set(record.allKeys()) == ["walletName", "themeID", "variantID", "network", "payload", "createdAt", "formatVersion"])
        #expect(record.recordType == "Backup")
        #expect(record.recordID.recordName == "abc")

        // Made without a look (a backup of a wallet that has none to say), the record has none either.
        let plain = CloudKitBackupStore.makeRecord(id: "abc", walletName: "Savings", payload: Self.payload, date: Self.date)
        #expect(Set(plain.allKeys()) == ["walletName", "network", "payload", "createdAt", "formatVersion"])
    }

    @Test func theLookIsReadBackAndIsChangedWithoutTouchingTheEncryptedPart() throws {
        let record = CloudKitBackupStore.makeRecord(
            id: "abc", walletName: "Savings", payload: Self.payload, date: Self.date,
            appearance: WalletAppearance(themeID: "glow", variantID: "ember")
        )
        #expect(try #require(CloudKitBackupStore.backup(from: record)).appearance == WalletAppearance(themeID: "glow", variantID: "ember"))

        CloudKitBackupStore.set(WalletAppearance(themeID: "wave", variantID: "sky"), on: record)
        let changed = try #require(CloudKitBackupStore.backup(from: record))
        #expect(changed.appearance == WalletAppearance(themeID: "wave", variantID: "sky"))
        #expect(changed.payload == Self.payload && changed.name == "Savings")
    }

    /// What is read from iCloud isn't trusted: a look that isn't made of two short strings is left out, and what is left is only ever
    /// looked up among this version's themes.
    @Test func aLookThatIsNotOursIsLeftOut() throws {
        let record = CloudKitBackupStore.makeRecord(id: "abc", walletName: "Savings", payload: Self.payload, date: Self.date)
        record["themeID"] = String(repeating: "x", count: 500) as CKRecordValue
        record["variantID"] = "sky" as CKRecordValue
        #expect(try #require(CloudKitBackupStore.backup(from: record)).appearance == nil)

        record["themeID"] = 7 as CKRecordValue
        #expect(try #require(CloudKitBackupStore.backup(from: record)).appearance == nil)
    }

    @Test func aRecordOfAnotherKindOrWithAFieldMissingIsNotABackup() {
        let other = CKRecord(recordType: "Something", recordID: CKRecord.ID(recordName: "x"))
        #expect(CloudKitBackupStore.backup(from: other) == nil)

        let noPayload = CloudKitBackupStore.makeRecord(id: "abc", walletName: "Savings", payload: Self.payload, date: Self.date)
        noPayload["payload"] = nil
        #expect(CloudKitBackupStore.backup(from: noPayload) == nil)
    }
}

@MainActor
struct MockICloudBackupStoreTests {
    @Test func itStartsWithTheSampleBackup() async throws {
        let store = MockICloudBackupStore(hasSamples: true)
        #expect(try await store.walletsBackup()?.date == ICloudBackup.sampleDate)
        // The older backups, one for each wallet, are only ever in a real iCloud.
        #expect(try await store.backups().isEmpty)
    }

    @Test func itCanStartWithNone() async throws {
        #expect(try await MockICloudBackupStore(hasSamples: false).backups().isEmpty)
    }

    @Test func aSavedBackupReplacesTheLastAndTheBackupIsRead() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        #expect(try await store.walletsBackup() == nil)
        let first = try await store.saveWalletsBackup(payload: Data([1]), replacing: nil)
        let second = try await store.saveWalletsBackup(payload: Data([2]), replacing: first.revision)
        #expect(try await store.walletsBackup() == second)
        #expect(second.payload == Data([2]))
    }

    /// Two phones: the one that saves from an older version doesn't write over what the other saved.
    @Test func anUpdateMadeFromAnOlderVersionIsRefused() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let first = try await store.saveWalletsBackup(payload: Data([1]), replacing: nil)
        _ = try await store.saveWalletsBackup(payload: Data([2]), replacing: first.revision)
        await #expect(throws: BackupStoreError.conflict) {
            _ = try await store.saveWalletsBackup(payload: Data([3]), replacing: first.revision)
        }
        // And a first backup isn't made over one that is there.
        await #expect(throws: BackupStoreError.conflict) {
            _ = try await store.saveWalletsBackup(payload: Data([4]), replacing: nil)
        }
    }

    @Test func aDeletedBackupIsGoneAndDeletingAgainIsFine() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        _ = try await store.saveWalletsBackup(payload: Data([1]), replacing: nil)
        try await store.deleteWalletsBackup()
        #expect(try await store.walletsBackup() == nil)
        try await store.deleteWalletsBackup()
    }
}
