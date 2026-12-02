//
//  BackupPassword.swift
//  Glid
//

import Foundation

/// The rules for the password an iCloud backup is encrypted with, and how strong it looks: weak is refused, okay and strong are
/// accepted, and the strength is shown so a person can see that a stronger one is possible. A special character or a number is never
/// required on its own (see `docs/KEY-HANDLING.md`): a mix of kinds of characters raises the strength, and so does length.
nonisolated enum BackupPassword {
    /// The fewest characters a password can have.
    static let minimumLength = 8

    enum Strength: Equatable {
        case weak
        case okay
        case strong
    }

    /// Whether it can be used: anything that isn't weak.
    static func isAcceptable(_ password: String) -> Bool {
        strength(of: password) != .weak
    }

    static func isCommon(_ password: String) -> Bool {
        common.contains(password.lowercased())
    }

    /// How strong it looks, from its length and how many kinds of characters it has (lowercase, capitals, digits and everything else,
    /// a space included).
    /// - Weak: under 8 characters, a very common password, hardly any different characters, or 8 or 9 characters of one or two kinds.
    /// - Okay: 8 or 9 characters of three or more kinds, or 10 or more of any.
    /// - Strong: 12 or more characters of two or more kinds, or 16 or more of any. Never under 12.
    static func strength(of password: String) -> Strength {
        let length = password.count
        if length < minimumLength || isCommon(password) || Set(password).count <= 3 { return .weak }
        let kinds = kindsOfCharacters(in: password)
        if length >= 16 || (length >= 12 && kinds >= 2) { return .strong }
        if length >= 10 || kinds >= 3 { return .okay }
        return .weak
    }

    /// How many of lowercase letters, capitals, digits and everything else it has.
    private static func kindsOfCharacters(in password: String) -> Int {
        var kinds: Set<Int> = []
        for character in password {
            if character.isLowercase { kinds.insert(0) }
            else if character.isUppercase { kinds.insert(1) }
            else if character.isNumber { kinds.insert(2) }
            else { kinds.insert(3) }
        }
        return kinds.count
    }

    /// A short list of the passwords tried first, in lowercase, from those 8 characters or more (shorter ones are too short anyway).
    private static let common: Set<String> = [
        "password", "password1", "password12", "password123", "password1234", "password!", "passw0rd", "p@ssw0rd", "p@ssword",
        "12345678", "123456789", "1234567890", "12341234", "11111111", "00000000", "87654321", "987654321", "123123123",
        "qwertyui", "qwerty123", "qwertyuiop", "qwerty12", "1q2w3e4r", "1qaz2wsx", "asdfghjk", "zxcvbnm1", "abcd1234", "abc12345",
        "iloveyou", "iloveyou1", "letmein1", "letmein123", "welcome1", "welcome123", "monkey123", "dragon123", "sunshine",
        "football", "baseball", "superman", "trustno1", "admin123", "administrator", "changeme", "default1",
        "bitcoin1", "bitcoin12", "bitcoin123", "bitcoins", "satoshi1", "satoshi21", "cryptocurrency", "blockchain", "mybitcoin",
        "glidglid", "glid1234", "mywallet", "mywallet1", "mybackup", "backup123", "icloud123"
    ]
}
