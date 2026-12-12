//
//  DisplayCurrencyRestoreTests.swift
//  GlidTests
//

import Foundation
import Testing
@testable import Glid

/// The display currency a backup holds is put on a phone that restores it, unless the person has chosen one there.
struct DisplayCurrencyRestoreTests {
    private func freshDefaults() -> UserDefaults {
        let name = "DisplayCurrencyRestoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func aPhoneWithNoChoiceTakesTheBackupsCurrency() {
        let defaults = freshDefaults()
        ICloudBackupManager.applyDisplayCurrency("GBP", to: defaults)
        #expect(defaults.string(forKey: Currency.storageKey) == "GBP")
    }

    @Test func aCurrencyChosenOnThePhoneIsKept() {
        let defaults = freshDefaults()
        defaults.set("EUR", forKey: Currency.storageKey)
        ICloudBackupManager.applyDisplayCurrency("GBP", to: defaults)
        #expect(defaults.string(forKey: Currency.storageKey) == "EUR")
    }

    @Test func aBackupWithNoCurrencyOrAnUnsupportedOneChangesNothing() {
        let defaults = freshDefaults()
        ICloudBackupManager.applyDisplayCurrency(nil, to: defaults)
        ICloudBackupManager.applyDisplayCurrency("XYZ", to: defaults)
        #expect(defaults.string(forKey: Currency.storageKey) == nil)
    }
}
