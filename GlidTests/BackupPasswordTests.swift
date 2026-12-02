//
//  BackupPasswordTests.swift
//  GlidTests
//

import Testing
@testable import Glid

/// Checks the rules for the iCloud backup password: what is accepted, and how strong it is said to be.
struct BackupPasswordTests {
    @Test func needsEightCharacters() {
        #expect(!BackupPassword.isAcceptable(""))
        #expect(!BackupPassword.isAcceptable("Se7en!x"))
        #expect(BackupPassword.isAcceptable("Eight8xx"))
    }

    @Test func noSpecialCharacterOrNumberIsRequired() {
        #expect(BackupPassword.isAcceptable("onlyletters"))
        #expect(BackupPassword.isAcceptable("OnlyLetters"))
    }

    @Test(arguments: ["password", "PASSWORD", "Password123", "12345678", "iloveyou"])
    func refusesACommonPassword(_ password: String) {
        #expect(BackupPassword.isCommon(password))
        #expect(!BackupPassword.isAcceptable(password))
    }

    @Test func countsCharactersNotBytes() {
        // Eight characters, of which most take several bytes.
        #expect(BackupPassword.isAcceptable("Пароль12"))
        #expect(!BackupPassword.isAcceptable("Пароль1"))
    }

    @Test(arguments: ["short", "eightxxx", "Eightxxx", "ninechars", "aaaaaaaaaaaaaaaaaaaa", "password123"])
    func weakIsRefused(_ password: String) {
        #expect(BackupPassword.strength(of: password) == .weak)
        #expect(!BackupPassword.isAcceptable(password))
    }

    @Test(arguments: ["Ab1defgh", "tencharsok", "twelveletter", "Aa1!Bb2@Cc3"])
    func okayIsAccepted(_ password: String) {
        #expect(BackupPassword.strength(of: password) == .okay)
        #expect(BackupPassword.isAcceptable(password))
    }

    @Test func neverStrongUnderTwelve() {
        #expect(BackupPassword.strength(of: "Aa1!Bb2@Cc3") != .strong)
    }

    @Test(arguments: ["Twelve12chars", "correct horse battery", "sixteenletterslc"])
    func strongIsAccepted(_ password: String) {
        #expect(BackupPassword.strength(of: password) == .strong)
        #expect(BackupPassword.isAcceptable(password))
    }
}
