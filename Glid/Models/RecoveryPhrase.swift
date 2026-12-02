//
//  RecoveryPhrase.swift
//  Glid
//

import BitcoinDevKit
import CryptoKit
import Foundation

/// The words that back up a wallet's keys, in order.
///
/// A real wallet's phrase comes from `generate()` and is kept in the Keychain only (see `CLAUDE.md`). The `placeholder`
/// is the design's words: never use them for a wallet that holds funds.
struct RecoveryPhrase: Equatable {
    let words: [String]

    static let placeholder = RecoveryPhrase(words: [
        "gloom", "police", "stamp", "kid", "equal", "manual",
        "autumn", "jealous", "later", "latin", "raw", "scorpion"
    ])

    /// A new random phrase, made by BDK from the system's random number generator.
    static func generate() -> RecoveryPhrase {
        RecoveryPhrase(words: Mnemonic(wordCount: .words12).description.split(separator: " ").map(String.init))
    }

    /// How many words a new phrase has.
    static let wordCount = 12

    /// How many words a phrase to import can have: 12 and 24 are the usual, and the others are valid too.
    static let validLengths = [12, 15, 18, 21, 24]

    /// Whether `words` are a valid BIP39 phrase: every word is on the list, and the checksum the last word carries
    /// matches the others. It catches a mistyped or misplaced word, which would otherwise import a different, empty
    /// wallet without any warning.
    static func isValid(_ words: [String]) -> Bool {
        guard validLengths.contains(words.count) else { return false }
        var bits: [Bool] = []
        for word in words {
            guard let index = BIP39Wordlist.indices[word] else { return false }
            // Each word is 11 bits, most significant first.
            for shift in stride(from: 10, through: 0, by: -1) {
                bits.append((index >> shift) & 1 == 1)
            }
        }
        // The last 1/33 of the bits is the checksum: the first bits of the SHA-256 of the rest.
        let checksumLength = bits.count / 33
        let entropyBits = bits.dropLast(checksumLength)
        let entropy = stride(from: 0, to: entropyBits.count, by: 8).map { start in
            entropyBits[start..<start + 8].reduce(UInt8(0)) { ($0 << 1) | ($1 ? 1 : 0) }
        }
        let hash = Array(SHA256.hash(data: Data(entropy)))
        return (0..<checksumLength).allSatisfy { bit in
            let expected = (hash[bit / 8] >> UInt8(7 - bit % 8)) & 1 == 1
            return bits[entropyBits.count + bit] == expected
        }
    }
}

/// A wallet's recovery phrase and, if it has one, its passphrase: all that is needed to make the wallet again, so all that an iCloud
/// backup holds. Without the passphrase the same words are a different, empty wallet. With the address type the wallet uses, which
/// a restore then needn't search for; a backup made before it was kept has none.
struct RecoverySecret: Equatable {
    let phrase: RecoveryPhrase
    let passphrase: String?
    let scheme: AddressScheme?

    init(phrase: RecoveryPhrase, passphrase: String?, scheme: AddressScheme? = nil) {
        self.phrase = phrase
        self.passphrase = passphrase
        self.scheme = scheme
    }
}
