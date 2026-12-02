//
//  BackupCrypto.swift
//  Glid
//

import Clibsodium
import CryptoKit
import Foundation

/// Encrypts a wallet's secret with a password, and opens it again: what goes to iCloud is only what this makes, so iCloud (and anyone
/// who gets into the Apple ID) only ever holds ciphertext. See "Backup" in `docs/KEY-HANDLING.md`.
///
/// The key comes from the password with Argon2id (libsodium's `crypto_pwhash`, which is slow and needs a lot of memory on purpose, so
/// guessing passwords is costly), and the secret is sealed with ChaCha20-Poly1305 (CryptoKit). A backup is:
///
///     version (1 byte) | key derivation (1 byte) | ops limit (4, big-endian) | memory limit in bytes (4, big-endian) | salt (16)
///     | nonce (12) | ciphertext | tag (16)
///
/// The first 26 bytes are the header. It is authenticated along with the secret, so changing the settings in it makes opening fail.
/// The settings are in the header so they can be raised later: a backup is opened with the ones it was made with.
///
/// Both ways take a second or two and a lot of memory, so call them off the main thread.
nonisolated enum BackupCrypto {
    /// How costly each password guess is. Argon2id's passes over the memory, and how much memory it uses, in bytes.
    struct KeySettings: Equatable {
        let opsLimit: UInt32
        let memLimit: UInt32

        /// libsodium's "moderate" level: 3 passes over 256 MiB, well above OWASP's minimum for Argon2id (2 passes over 19 MiB). It runs
        /// once per backup, so it can afford to.
        static let moderate = KeySettings(opsLimit: 3, memLimit: 268_435_456)

        /// What a backup being opened may ask for: a damaged or tampered header must not make the phone try to use gigabytes.
        fileprivate static let allowedOps: ClosedRange<UInt32> = 1...10
        fileprivate static let allowedMemory: ClosedRange<UInt32> = 8_388_608...1_073_741_824
        fileprivate var isAllowed: Bool { Self.allowedOps.contains(opsLimit) && Self.allowedMemory.contains(memLimit) }
    }

    enum Failure: Error, Equatable {
        /// Too short, or not a backup at all.
        case notABackup
        /// Made by a newer version of the app, or with a way of deriving the key this one doesn't know.
        case unsupported
        /// The password is wrong, or the backup has been changed. They can't be told apart, and it must not be possible to.
        case wrongPasswordOrDamaged
        /// libsodium couldn't start, or ran out of memory.
        case keyDerivationFailed
    }

    // MARK: - The format

    private static let currentVersion: UInt8 = 1
    private static let argon2id13: UInt8 = 1
    private static let saltLength = 16
    private static let keyLength = 32
    private static let nonceLength = 12
    private static let tagLength = 16
    private static let headerLength = 1 + 1 + 4 + 4 + saltLength

    // MARK: - Sealing and opening

    /// The backup of `secret`, encrypted with `password`, with a new random salt and nonce.
    static func seal(_ secret: Data, password: String, settings: KeySettings = .moderate) throws -> Data {
        // Swift's own generator is the system's secure one.
        let salt = Data((0..<saltLength).map { _ in UInt8.random(in: .min ... .max) })
        return try seal(secret, password: password, settings: settings, salt: salt, nonce: ChaChaPoly.Nonce())
    }

    /// The same with the salt and nonce given, for a test to get the same bytes each time. Never for a real backup: a nonce must not be
    /// used twice with the same key.
    static func seal(_ secret: Data, password: String, settings: KeySettings, salt: Data, nonce: ChaChaPoly.Nonce) throws -> Data {
        guard settings.isAllowed, salt.count == saltLength else { throw Failure.unsupported }
        let header = makeHeader(settings: settings, salt: salt)
        let key = try deriveKey(password: password, salt: salt, settings: settings)
        let box = try ChaChaPoly.seal(secret, using: key, nonce: nonce, authenticating: header)
        return header + box.combined
    }

    /// The secret inside `backup`, if `password` is the one it was made with and it hasn't been changed.
    static func open(_ backup: Data, password: String) throws -> Data {
        // `Data` can start anywhere in a bigger one: index from its own start.
        let backup = Data(backup)
        guard backup.count >= headerLength + nonceLength + tagLength else { throw Failure.notABackup }
        let header = backup.prefix(headerLength)
        guard header[0] == currentVersion, header[1] == argon2id13 else { throw Failure.unsupported }
        let settings = KeySettings(opsLimit: readUInt32(header, at: 2), memLimit: readUInt32(header, at: 6))
        guard settings.isAllowed else { throw Failure.unsupported }
        let salt = header.suffix(saltLength)

        let key = try deriveKey(password: password, salt: Data(salt), settings: settings)
        do {
            let box = try ChaChaPoly.SealedBox(combined: backup.dropFirst(headerLength))
            return try ChaChaPoly.open(box, using: key, authenticating: header)
        } catch {
            throw Failure.wrongPasswordOrDamaged
        }
    }

    // MARK: - The key

    /// The key for `password`: Argon2id of its text in a standard form, so the same password typed on another keyboard (a letter with
    /// its accent as one character or as two) gives the same key.
    static func deriveKey(password: String, salt: Data, settings: KeySettings) throws -> SymmetricKey {
        guard sodium_init() >= 0 else { throw Failure.keyDerivationFailed }
        // The text without the end-of-string zero `utf8CString` adds, in the compatibility-composed form (NFKC).
        var secret = Array(password.precomposedStringWithCompatibilityMapping.utf8CString.dropLast())
        var key = [UInt8](repeating: 0, count: keyLength)
        defer {
            sodium_memzero(&secret, secret.count)
            sodium_memzero(&key, key.count)
        }

        let status = salt.withUnsafeBytes { salt -> Int32 in
            guard let saltPointer = salt.bindMemory(to: UInt8.self).baseAddress else { return -1 }
            return crypto_pwhash(
                &key, UInt64(keyLength),
                secret, UInt64(secret.count),
                saltPointer,
                UInt64(settings.opsLimit), Int(settings.memLimit),
                crypto_pwhash_alg_argon2id13()
            )
        }
        guard status == 0 else { throw Failure.keyDerivationFailed }
        return SymmetricKey(data: key)
    }

    // MARK: - The header

    private static func makeHeader(settings: KeySettings, salt: Data) -> Data {
        var header = Data([currentVersion, argon2id13])
        header += bytes(of: settings.opsLimit)
        header += bytes(of: settings.memLimit)
        header += salt
        return header
    }

    private static func bytes(of value: UInt32) -> Data {
        Data([UInt8(value >> 24 & 0xFF), UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)])
    }

    private static func readUInt32(_ data: Data, at offset: Int) -> UInt32 {
        let start = data.startIndex + offset
        return data[start..<start + 4].reduce(0) { $0 << 8 | UInt32($1) }
    }
}
