//
//  PINStore.swift
//  Glid
//

import CommonCrypto
import Foundation
import Security

/// Keeps the app's PIN in the Keychain, never the PIN itself: a salted, slow hash of it (PBKDF2), which is all that is needed
/// to check one that is typed. It stays on this device and is readable only while the phone is unlocked.
nonisolated enum PINStore {
    private static let service = (Bundle.main.bundleIdentifier ?? "Glid") + ".app-pin"
    private static let account = "pin"
    private static let saltLength = 16
    private static let hashLength = 32
    /// How many rounds the hash goes through: a few hundredths of a second on a phone, which is nothing for a person typing a
    /// PIN and a great deal for anyone trying every one of the 10,000 there are.
    private static let rounds: UInt32 = 100_000

    /// Whether a PIN has been saved.
    static var exists: Bool {
        stored() != nil
    }

    /// Saves `pin`, replacing the one there was. Returns false if the Keychain refused it.
    @discardableResult
    static func save(_ pin: String) -> Bool {
        var salt = Data(count: saltLength)
        let status = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, saltLength, $0.baseAddress!) }
        guard status == errSecSuccess else { return false }
        let value = salt + hash(pin, salt: salt)

        delete()
        var query = baseQuery
        query[kSecValueData as String] = value
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    /// Whether `pin` is the one saved.
    static func verify(_ pin: String) -> Bool {
        guard let value = stored(), value.count == saltLength + hashLength else { return false }
        let salt = value.prefix(saltLength)
        let expected = value.suffix(hashLength)
        let candidate = hash(pin, salt: Data(salt))
        // Compared in the same time whatever the answer, so how long it takes says nothing about how close a guess was.
        var difference: UInt8 = 0
        for (a, b) in zip(candidate, expected) { difference |= a ^ b }
        return difference == 0
    }

    static func delete() {
        SecItemDelete(baseQuery as CFDictionary)
    }

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false
        ]
    }

    private static func stored() -> Data? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    private static func hash(_ pin: String, salt: Data) -> Data {
        let password = Array(pin.utf8)
        var derived = [UInt8](repeating: 0, count: hashLength)
        let status = salt.withUnsafeBytes { saltBytes in
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2),
                password.map { Int8(bitPattern: $0) }, password.count,
                saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                rounds,
                &derived, hashLength
            )
        }
        // A failed derivation gives a hash nothing can match: a wrong PIN, never a right one by accident.
        return status == kCCSuccess ? Data(derived) : Data(repeating: 0xFF, count: hashLength)
    }
}
