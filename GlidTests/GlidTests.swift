//
//  GlidTests.swift
//  GlidTests
//
//  Created by Lewis Webber on 25/10/2026.
//

import Foundation
import Testing
@testable import Glid

/// Checks the recovery phrase rules (BIP39) against the standard's published examples.
struct RecoveryPhraseTests {
    private static func words(_ phrase: String) -> [String] {
        phrase.split(separator: " ").map(String.init)
    }

    /// Phrases from the BIP39 test vectors (github.com/trezor/python-mnemonic, vectors.json), 12 and 24 words.
    @Test(arguments: [
        "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about",
        "legal winner thank year wave sausage worth useful legal winner thank yellow",
        "zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo wrong",
        "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon art"
    ])
    func acceptsStandardPhrases(_ phrase: String) {
        #expect(RecoveryPhrase.isValid(Self.words(phrase)))
    }

    @Test func rejectsABadChecksum() {
        // Twelve valid words, but the last one doesn't carry the right checksum.
        let phrase = Array(repeating: "abandon", count: 12)
        #expect(!RecoveryPhrase.isValid(phrase))
    }

    @Test func rejectsAWordThatIsNotOnTheList() {
        var phrase = Self.words("abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about")
        phrase[3] = "glid"
        #expect(!RecoveryPhrase.isValid(phrase))
    }

    @Test func rejectsAWrongNumberOfWords() {
        let eleven = Array(Self.words("abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about").dropLast())
        #expect(!RecoveryPhrase.isValid(eleven))
        #expect(!RecoveryPhrase.isValid([]))
    }

    @Test func aNewPhraseIsValid() {
        let phrase = RecoveryPhrase.generate()
        #expect(phrase.words.count == RecoveryPhrase.wordCount)
        #expect(RecoveryPhrase.isValid(phrase.words))
    }

    @Test func newPhrasesDiffer() {
        #expect(RecoveryPhrase.generate().words != RecoveryPhrase.generate().words)
    }
}

/// Checks that a phrase becomes the addresses every other wallet makes from it (BIP44, 49, 84 and 86), with the standards'
/// own example: the "abandon ... about" phrase, no passphrase. A wallet restored elsewhere with the same words must see the same money.
@MainActor
struct AddressDerivationTests {
    private nonisolated static let abandon = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"

    private func firstAddress(
        phrase: String = abandon,
        passphrase: String? = nil,
        network: BitcoinNetwork,
        scheme: AddressScheme
    ) throws -> String {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let keys = try WalletEngine.publicKeys(of: WalletSecret(phrase: phrase, passphrase: passphrase), network: network, scheme: scheme)
        let engine = try WalletEngine(
            publicKeys: keys,
            network: network,
            scheme: scheme,
            databaseURL: folder.appendingPathComponent("wallet.sqlite")
        )
        return try engine.receiveAddress()
    }

    // The first receive address of each standard, on the main network, from the standards' documents.
    @Test(arguments: [
        (AddressScheme.bip44, "1LqBGSKuX5yYUonjxT5qGfpUsXKYYWeabA"),
        (AddressScheme.bip49, "37VucYSaXLCAsxYyAPfbSi9eh4iEcbShgf"),
        (AddressScheme.bip84, "bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu"),
        (AddressScheme.bip86, "bc1p5cyxnuxmeuwuvkwfem96lqzszd02n6xdcjrs20cac6yqjjwudpxqkedrcr")
    ])
    func firstAddressMatchesTheStandard(scheme: AddressScheme, expected: String) throws {
        #expect(try firstAddress(network: .bitcoin, scheme: scheme) == expected)
    }

    /// Which wallet a phrase is, before any server is asked: its first address in each of the four ways it can be read. The same
    /// addresses the standards give, above.
    @Test func theFirstAddressOfEachWayIsMadeOnThePhone() throws {
        let addresses = try WalletImporter.firstAddresses(
            secret: WalletSecret(phrase: Self.abandon, passphrase: nil), network: .bitcoin
        )
        #expect(addresses == [
            .bip44: "1LqBGSKuX5yYUonjxT5qGfpUsXKYYWeabA",
            .bip49: "37VucYSaXLCAsxYyAPfbSi9eh4iEcbShgf",
            .bip84: "bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu",
            .bip86: "bc1p5cyxnuxmeuwuvkwfem96lqzszd02n6xdcjrs20cac6yqjjwudpxqkedrcr"
        ])
    }

    @Test func aPassphraseChangesEveryOne() throws {
        let plain = try WalletImporter.firstAddresses(secret: WalletSecret(phrase: Self.abandon, passphrase: nil), network: .bitcoin)
        let withPassphrase = try WalletImporter.firstAddresses(secret: WalletSecret(phrase: Self.abandon, passphrase: "x"), network: .bitcoin)
        #expect(Set(plain.values).isDisjoint(with: Set(withPassphrase.values)))
    }

    @Test func signetUsesTestAddresses() throws {
        #expect(try firstAddress(network: .signet, scheme: .bip84).hasPrefix("tb1q"))
    }

    @Test func aPassphraseGivesADifferentWallet() throws {
        let plain = try firstAddress(network: .bitcoin, scheme: .bip84)
        let withPassphrase = try firstAddress(passphrase: "TREZOR", network: .bitcoin, scheme: .bip84)
        #expect(plain != withPassphrase)
    }

    @Test func theSamePhraseAlwaysGivesTheSameAddress() throws {
        let first = try firstAddress(network: .bitcoin, scheme: .bip84)
        let second = try firstAddress(network: .bitcoin, scheme: .bip84)
        #expect(first == second)
    }
}
