//
//  BackupCryptoTests.swift
//  GlidTests
//

import CryptoKit
import Foundation
import Testing
@testable import Glid

/// Checks the iCloud backup's encryption: that the key is the one every other Argon2id implementation makes, that a backup opens
/// with its password and with nothing else, and that changing any part of it is noticed.
struct BackupCryptoTests {
    /// A cheap setting (one pass over 8 MiB) for the tests that don't need the real cost, which is a second or two and 256 MiB each.
    private static let cheap = BackupCrypto.KeySettings(opsLimit: 1, memLimit: 8_388_608)
    private static let password = "correct horse battery staple"
    private static let salt = Data(0..<16)
    private static let secret = Data("abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about".utf8)

    private static func hex(_ key: SymmetricKey) -> String {
        key.withUnsafeBytes { $0.map { String(format: "%02x", $0) }.joined() }
    }

    // MARK: The key

    /// Reference values made with OpenSSL 3.2's own Argon2id (`openssl kdf -keylen 32 ... ARGON2ID`), not with libsodium: password
    /// "correct horse battery staple", salt 00 01 ... 0f, one lane.
    @Test func theKeyIsTheOneOpenSSLMakes() throws {
        let cheapKey = try BackupCrypto.deriveKey(password: Self.password, salt: Self.salt, settings: Self.cheap)
        #expect(Self.hex(cheapKey) == "9aeef75313e585f492c33c5e12d82e9ad253b7dd78632d537e899cd4eddd789c")
    }

    /// The settings the app uses: 3 passes over 256 MiB.
    @Test func theRealSettingsMakeTheKeyOpenSSLMakes() throws {
        let key = try BackupCrypto.deriveKey(password: Self.password, salt: Self.salt, settings: .moderate)
        #expect(Self.hex(key) == "aad608b5866cef907f47d5cae529ed01a91301c92c5d5fef46e1a65e394e5742")
    }

    @Test func aPasswordTypedWithAccentsIsTheSameOnAnyKeyboard() throws {
        // "ä" as one character, and as an "a" and a combining diaeresis.
        let composed = try BackupCrypto.deriveKey(password: "P\u{00E4}ssword", salt: Self.salt, settings: Self.cheap)
        let decomposed = try BackupCrypto.deriveKey(password: "Pa\u{0308}ssword", salt: Self.salt, settings: Self.cheap)
        #expect(Self.hex(composed) == Self.hex(decomposed))
    }

    @Test func differentPasswordsOrSaltsMakeDifferentKeys() throws {
        let key = try BackupCrypto.deriveKey(password: Self.password, salt: Self.salt, settings: Self.cheap)
        let otherPassword = try BackupCrypto.deriveKey(password: Self.password + "!", salt: Self.salt, settings: Self.cheap)
        let otherSalt = try BackupCrypto.deriveKey(password: Self.password, salt: Data(1..<17), settings: Self.cheap)
        #expect(Self.hex(key) != Self.hex(otherPassword))
        #expect(Self.hex(key) != Self.hex(otherSalt))
    }

    // MARK: Sealing and opening

    @Test func aBackupOpensWithItsPassword() throws {
        let backup = try BackupCrypto.seal(Self.secret, password: Self.password, settings: Self.cheap)
        #expect(try BackupCrypto.open(backup, password: Self.password) == Self.secret)
    }

    @Test func aBackupOpensWithTheRealSettings() throws {
        let backup = try BackupCrypto.seal(Self.secret, password: Self.password)
        #expect(try BackupCrypto.open(backup, password: Self.password) == Self.secret)
    }

    @Test func aWrongPasswordDoesNotOpenIt() throws {
        let backup = try BackupCrypto.seal(Self.secret, password: Self.password, settings: Self.cheap)
        #expect(throws: BackupCrypto.Failure.wrongPasswordOrDamaged) {
            try BackupCrypto.open(backup, password: "correct horse battery stapler")
        }
    }

    @Test func theSamePasswordMakesADifferentBackupEachTime() throws {
        let first = try BackupCrypto.seal(Self.secret, password: Self.password, settings: Self.cheap)
        let second = try BackupCrypto.seal(Self.secret, password: Self.password, settings: Self.cheap)
        #expect(first != second)
    }

    @Test func theSecretIsNotInTheBackup() throws {
        let backup = try BackupCrypto.seal(Self.secret, password: Self.password, settings: Self.cheap)
        #expect(backup.range(of: Data("abandon".utf8)) == nil)
    }

    /// Changing any single byte of a backup, in its header (the settings and salt), its nonce, its ciphertext or its tag, makes it fail
    /// to open.
    @Test func changingAnyByteIsNoticed() throws {
        let backup = try BackupCrypto.seal(Self.secret, password: Self.password, settings: Self.cheap)
        for index in stride(from: 0, to: backup.count, by: 5) {
            var changed = backup
            changed[index] ^= 0x01
            #expect(throws: BackupCrypto.Failure.self) { try BackupCrypto.open(changed, password: Self.password) }
        }
    }

    // MARK: What isn't a backup

    @Test func somethingTooShortIsNotABackup() {
        #expect(throws: BackupCrypto.Failure.notABackup) { try BackupCrypto.open(Data(), password: Self.password) }
        #expect(throws: BackupCrypto.Failure.notABackup) { try BackupCrypto.open(Data(repeating: 1, count: 40), password: Self.password) }
    }

    @Test func aNewerVersionIsNotOpened() throws {
        var backup = try BackupCrypto.seal(Self.secret, password: Self.password, settings: Self.cheap)
        backup[0] = 2
        #expect(throws: BackupCrypto.Failure.unsupported) { try BackupCrypto.open(backup, password: Self.password) }
    }

    /// A header asking for gigabytes, or none, must not make the phone try.
    @Test func settingsOutOfRangeAreNotUsed() throws {
        var tooMuchMemory = try BackupCrypto.seal(Self.secret, password: Self.password, settings: Self.cheap)
        tooMuchMemory.replaceSubrange(6..<10, with: [0xFF, 0xFF, 0xFF, 0xFF])
        #expect(throws: BackupCrypto.Failure.unsupported) { try BackupCrypto.open(tooMuchMemory, password: Self.password) }

        var noPasses = try BackupCrypto.seal(Self.secret, password: Self.password, settings: Self.cheap)
        noPasses.replaceSubrange(2..<6, with: [0, 0, 0, 0])
        #expect(throws: BackupCrypto.Failure.unsupported) { try BackupCrypto.open(noPasses, password: Self.password) }
    }

    @Test func settingsOutOfRangeAreNotMadeEither() {
        let tooCheap = BackupCrypto.KeySettings(opsLimit: 1, memLimit: 1024)
        #expect(throws: BackupCrypto.Failure.unsupported) { try BackupCrypto.seal(Self.secret, password: Self.password, settings: tooCheap) }
    }

    // MARK: The format

    /// One whole backup, pinned: with the salt, the nonce and the settings fixed, the same bytes come out each time, so a change to the
    /// format, or to how the password becomes a key, can't happen unseen. The bytes weren't taken from this code: the key is OpenSSL's
    /// Argon2id (above), and the header, nonce, ciphertext and tag were made by a separate ChaCha20-Poly1305 written from RFC 8439
    /// (checked against the RFC's own test vector) with the header as the associated data, and agree with CryptoKit's.
    /// Layout: version 01, key derivation 01, 1 pass, 8 MiB, the salt 00..0f, the nonce 64..6f, then the ciphertext and the tag.
    @Test func theFormatDoesNotChange() throws {
        let nonce = try ChaChaPoly.Nonce(data: Data(100..<112))
        let backup = try BackupCrypto.seal(Self.secret, password: Self.password, settings: Self.cheap, salt: Self.salt, nonce: nonce)
        let hex = backup.map { String(format: "%02x", $0) }.joined()
        #expect(hex == "01010000000100800000000102030405060708090a0b0c0d0e0f6465666768696a6b6c6d6e6ff05a746497861c59afd80e69b92a9ab725453204da8fb43bd035da22a106a1699fbbcf389718ef316b12c0a3f1e5a3da8f0751a6fff31bfd2d6121c4774c1c11d354dc761e16b7ecb86195896207a2ea80f69d4aad574dc26b940ec7350acd9674e9344dc56ccdc15d15cb059d")
        #expect(try BackupCrypto.open(backup, password: Self.password) == Self.secret)
    }
}
