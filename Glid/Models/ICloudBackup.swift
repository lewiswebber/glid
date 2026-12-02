//
//  ICloudBackup.swift
//  Glid
//

import Foundation

/// A wallet backup found in the person's iCloud, encrypted with a password they chose when they made it: the secret `BackupCrypto`
/// made, kept by an `ICloudBackupStore` (see "Backup and recovery" in `CLAUDE.md`). The mock's samples hold nothing: they all have the
/// same password, and any opens one while `DevSettings.acceptsAnyBackupPassword` is on.
struct ICloudBackup: Identifiable, Equatable {
    /// What the store knows it by: the record's name in CloudKit, a sample's name.
    let id: String
    /// The wallet's name, which is readable without the password so a list of backups can show it. It follows a rename, as the look does.
    var name: String
    let date: Date
    /// The wallet's secret, encrypted by `BackupCrypto`: all there is to open with the password. Nil for the samples, which hold nothing.
    let payload: Data?
    /// The theme and variant the wallet had, kept readable beside its name (not in the encrypted part: they aren't secret, and so they can
    /// follow the wallet when it changes, without the password). Nil for a backup made before they were kept, and for the samples.
    var appearance: WalletAppearance?

    /// The password every sample backup is encrypted with.
    static let samplePassword = "pppppppp"

    /// When the sample backups were made: 11 Nov 2026, 14:11.
    private static let sampleDate = Calendar.current.date(
        from: DateComponents(year: 2026, month: 11, day: 11, hour: 14, minute: 11)
    ) ?? .now

    /// The mock's wallets (`MockData/wallets 2.json`) with the look each has there, so a backup's circle matches its wallet's.
    static let samples = [
        (name: "Personal", variant: "sky"),
        (name: "Business", variant: "sunset"),
        (name: "Savings", variant: "graphite"),
        (name: "Family", variant: "sand")
    ].map {
        ICloudBackup(
            id: $0.name, name: $0.name, date: sampleDate, payload: nil,
            appearance: WalletAppearance(themeID: "color", variantID: $0.variant)
        )
    }

    /// When it was made, like "Nov 11, 2026 at 14:11".
    var dateText: String {
        date.formatted(.dateTime.month(.abbreviated).day().year().hour(.twoDigits(amPM: .omitted)).minute())
    }

    /// Whether `password` opens a sample backup, which holds nothing to open. Any does while `DevSettings.acceptsAnyBackupPassword` is on,
    /// and only with the mock data: with real wallets none ever does, and a real backup is opened by decrypting it (`BackupService.open`).
    func opens(with password: String) -> Bool {
        guard DevSettings.dataSource == .mock else { return false }
        return DevSettings.acceptsAnyBackupPassword || password == Self.samplePassword
    }
}
