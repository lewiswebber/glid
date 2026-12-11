//
//  ICloudBackup.swift
//  Glid
//

import Foundation

/// An older backup found in the person's iCloud: one wallet, encrypted with a password chosen when it was made (the secret `BackupCrypto`
/// made, kept by an `ICloudBackupStore`). They are no longer made, but they still open when a wallet is brought back from iCloud. The one
/// backup that holds all the wallets is `WalletsBackup` and `BackupContents`.
struct ICloudBackup: Identifiable, Equatable {
    /// What the store knows it by: the record's name in CloudKit.
    let id: String
    /// The wallet's name, which is readable without the password so a list of backups can show it.
    var name: String
    let date: Date
    /// The wallet's secret, encrypted by `BackupCrypto`: all there is to open with the password.
    let payload: Data
    /// The theme and variant the wallet had, kept readable beside its name. Nil for a backup made before they were kept.
    var appearance: WalletAppearance?

    /// The password the mock's sample backup is encrypted with (any opens it while `DevSettings.acceptsAnyBackupPassword` is on).
    static let samplePassword = "pppppppp"

    /// When the mock's sample backup was made: 11 Nov 2026, 14:11.
    static let sampleDate = Calendar.current.date(
        from: DateComponents(year: 2026, month: 11, day: 11, hour: 14, minute: 11)
    ) ?? .now

    /// When it was made, like "Nov 11, 2026 at 14:11".
    var dateText: String {
        date.formatted(.dateTime.month(.abbreviated).day().year().hour(.twoDigits(amPM: .omitted)).minute())
    }
}
