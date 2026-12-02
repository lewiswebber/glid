//
//  DevSettings.swift
//  Glid
//

import Foundation

/// Switches for development. They change how the app starts, not how it looks.
enum DevSettings {
    /// Where the wallets come from.
    enum DataSource {
        /// The sample wallets in `MockData/wallets.json`: for designing and testing screens quickly.
        case mock
        /// The real wallets on this device.
        case live
    }

    /// What a debug build runs. Change it and rebuild to switch. Options: .mock .signet .mainnet. Signet's coins have no value, so a
    /// wallet can be tested freely: free coins come from a signet faucet. Mainnet is real money, so use it on purpose.
    private static let debugEnvironment: AppEnvironment = .signet

    private static let isDebugBuild: Bool = {
        #if DEBUG
        true
        #else
        false
        #endif
    }()

    /// What the app runs on. A release build is always mainnet (see `AppEnvironment.resolved`), so the mock and signet can't ship.
    static let environment = AppEnvironment.resolved(chosen: debugEnvironment, isDebugBuild: isDebugBuild)

    /// Where the wallets come from, which follows from the environment: always `.live` in a release build, so the mock can't ship.
    static let dataSource = environment.dataSource

    /// The network new real wallets are made on.
    static let network = environment.network

    /// Whether the import screen offers the passphrase (under Advanced). Off: few people have one, and fewer know what it is, so
    /// it would only confuse. The code stays, to bring back if people who need it can't import without it.
    static let showsImportPassphrase = false

    /// At which wrong PIN in a row the person has to wait before they can try again: the third. The wait is 30 seconds, and doubles with
    /// each wrong one after that, up to a quarter of an hour.
    static let wrongPINsBeforeWait = 3

    /// How long, in seconds, a pull to refresh can take before its text changes from "Loading..." to "Still loading...", so nobody
    /// thinks the app has crashed. Set it to 1 to see it with the mock, whose refresh takes up to 3 seconds.
    static let stillLoadingAfter: TimeInterval = 6

    /// How a new real wallet derives its addresses. Always `bip84` for people. Changing it makes a wallet that another
    /// wallet would have made, to test importing a phrase whose money isn't under the usual one: make one, fund it, delete the
    /// app, and import its phrase.
    static let newWalletScheme = AddressScheme.bip84

    /// How fast a payment is meant to arrive, which sets the network fee it pays. Fast is likely to arrive in the next block
    /// and costs a little more than normal, which is worth it. The person doesn't choose yet.
    static let feeSpeed = FeeSpeed.fast

    /// How long the mock's "Sending your payment" screen lasts before the confirmation, to look at it (a real payment takes as
    /// long as it takes, but never less than `SendView.minimumSendDuration`).
    static let mockSendDuration: TimeInterval = 3

    /// True: the offline indicator shows whatever the connection is, to design with it. (To test the real thing, turn the phone's
    /// connection off.)
    static let simulatesOffline = false

    /// True: the app says Touch ID, and shows its fingerprint, on any phone, to design with that screen.
    static let simulatesTouchID = false

    /// True: the app opens on the Get Started screen. False: it opens straight on the wallet, which is quicker
    /// while working on the wallet screen.
    static let startsOnGetStarted = false

    /// True: the mock's Get Started offers to bring back some wallets "from before", to design that sheet with. A real install offers only
    /// the wallets whose keys are in the Keychain without a record.
    static let mockFoundWallets = true

    /// True: Import from iCloud lists the sample backups. False: it finds none, to see that screen.
    static let iCloudHasBackups = true

    /// True: any password opens a sample iCloud backup, so testers aren't stuck on the password screen while those backups are mocks
    /// (they hold nothing to open). False: only `ICloudBackup.samplePassword` does. For the mock only: `ICloudBackup.opens(with:)` is false
    /// with real wallets whatever this says, so it can never reach `.live`.
    static let acceptsAnyBackupPassword = true

    /// True: with the mock data, any 12 words from the list import a wallet, whatever their order, so testers needn't have a
    /// valid phrase at hand. Never applies to real wallets, which always check the phrase (`RecoveryPhrase.isValid`).
    static let acceptsAnyRecoveryPhrase = true
}
