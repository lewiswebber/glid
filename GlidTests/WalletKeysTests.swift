//
//  WalletKeysTests.swift
//  GlidTests
//

import BitcoinDevKit
import Foundation
import Testing
@testable import Glid

/// The wallet is open with public keys only, and its secret is read to sign. These check the two halves meet: a wallet opened that way is
/// the wallet it was, and a payment built by it is signed by a wallet that exists for the signing alone.
@MainActor
struct WalletKeysTests {
    private nonisolated static let abandon = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"
    private static let secret = WalletSecret(phrase: abandon, passphrase: nil)

    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("wallet.sqlite")
    }

    @Test(arguments: AddressScheme.allCases)
    func thePublicKeysHoldNothingThatCanSign(scheme: AddressScheme) throws {
        let keys = try WalletEngine.publicKeys(of: Self.secret, network: .bitcoin, scheme: scheme)
        for descriptor in [keys.receiving, keys.change] {
            #expect(descriptor.contains("xpub"))
            #expect(!descriptor.contains("xprv") && !descriptor.contains("tprv") && !descriptor.localizedCaseInsensitiveContains("abandon"))
        }
        #expect(keys.receiving != keys.change)
    }

    /// A wallet opened with its secret before this was kept is opened with its public keys now, and is the same one: same address, and the
    /// next unused one carries on where it was.
    @Test func aWalletOpenedWithItsSecretBeforeOpensWithPublicKeys() throws {
        let file = temporaryFile()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)

        // As it was made then: with the private descriptors.
        let key = DescriptorSecretKey(
            networkKind: .main, mnemonic: try Mnemonic.fromString(mnemonic: Self.abandon), password: nil
        )
        let persister = try Persister.newSqlite(path: file.path)
        let old = try BitcoinDevKit.Wallet(
            descriptor: AddressScheme.bip84.descriptor(secretKey: key, keychain: .external, networkKind: .main),
            changeDescriptor: AddressScheme.bip84.descriptor(secretKey: key, keychain: .internal, networkKind: .main),
            network: .bitcoin,
            persister: persister
        )
        let first = old.nextUnusedAddress(keychain: .external).address.description
        _ = try old.persist(persister: persister)

        let keys = try WalletEngine.publicKeys(of: Self.secret, network: .bitcoin, scheme: .bip84)
        let engine = try WalletEngine(publicKeys: keys, network: .bitcoin, scheme: .bip84, databaseURL: file)
        #expect(first == "bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu")
        #expect(try engine.receiveAddress() == first)
        #expect(engine.firstAddress == first)
    }

    /// A funding transaction that pays `script`, made by hand: one input that spends nothing real, one output.
    private func funding(paying script: Data, sats: UInt64) throws -> BitcoinDevKit.Transaction {
        var bytes = Data([0x02, 0x00, 0x00, 0x00, 0x01])
        bytes += Data(repeating: 0x11, count: 32) + Data([0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0x01])
        bytes += withUnsafeBytes(of: sats.littleEndian) { Data($0) }
        bytes += Data([UInt8(script.count)]) + script + Data([0x00, 0x00, 0x00, 0x00])
        return try Transaction(transactionBytes: bytes)
    }

    /// A payment of 40,000 sats built by a wallet with public keys only, from a coin that has been paid to it, and the engine that is open
    /// for the same wallet.
    private func buildPayment(scheme: AddressScheme) throws -> (engine: WalletEngine, watch: BitcoinDevKit.Wallet, psbt: Psbt, folder: URL) {
        let file = temporaryFile()
        let keys = try WalletEngine.publicKeys(of: Self.secret, network: .bitcoin, scheme: scheme)
        let engine = try WalletEngine(publicKeys: keys, network: .bitcoin, scheme: scheme, databaseURL: file)

        let watch = try BitcoinDevKit.Wallet(
            descriptor: Descriptor(descriptor: keys.receiving, networkKind: .main),
            changeDescriptor: Descriptor(descriptor: keys.change, networkKind: .main),
            network: .bitcoin,
            persister: Persister.newInMemory()
        )
        let address = watch.revealNextAddress(keychain: .external).address
        let fundingTx = try funding(paying: address.scriptPubkey().toBytes(), sats: 100_000)
        watch.applyUnconfirmedTxs(unconfirmedTxs: [UnconfirmedTx(tx: fundingTx, lastSeen: 1_700_000_000)])

        let destination = try Address(address: "bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu", network: .bitcoin)
        let psbt = try TxBuilder()
            .feeRate(feeRate: FeeRate.fromSatPerVb(satVb: 2))
            .addUtxos(outpoints: [OutPoint(txid: fundingTx.computeTxid(), vout: 0)])
            .manuallySelectedOnly()
            .addRecipient(script: destination.scriptPubkey(), amount: Amount.fromSat(satoshi: 40_000))
            .finish(wallet: watch)
        return (engine, watch, psbt, file.deletingLastPathComponent())
    }

    /// The whole way a payment goes: built by a wallet with public keys only (the one that is open), signed by a wallet made from the secret
    /// for the purpose, and finished into a transaction that can be sent.
    @Test(arguments: AddressScheme.allCases)
    func aPaymentBuiltWithPublicKeysIsSignedWithTheSecretAndFinishes(scheme: AddressScheme) throws {
        let (engine, watch, psbt, folder) = try buildPayment(scheme: scheme)
        defer { try? FileManager.default.removeItem(at: folder) }

        // Not signed by what built it: nothing there could.
        #expect(try watch.sign(psbt: psbt) == false)
        #expect(try engine.sign(psbt, with: Self.secret))
        let transaction = try psbt.extractTx()
        #expect(transaction.input().count == 1)
    }

    @Test func aSecretThatIsNotThisWalletsSignsNothing() throws {
        let (engine, _, psbt, folder) = try buildPayment(scheme: .bip84)
        defer { try? FileManager.default.removeItem(at: folder) }
        let other = WalletSecret(phrase: Self.abandon, passphrase: "another wallet")
        #expect(throws: SendError.self) { try engine.sign(psbt, with: other) }
    }
}

/// Where the wallets' files are kept, and how the app locks.
@MainActor
struct LiveStorageAndLockTests {
    @Test func theFolderIsKeptOutOfBackupsAndItsChainFilesStayReadable() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A chain file from before the folder was prepared.
        let database = folder.appendingPathComponent("wallet.sqlite")
        try Data([1, 2, 3]).write(to: database)

        try LiveStorage.prepare(directory: folder)
        #expect(try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #expect(try Data(contentsOf: database) == Data([1, 2, 3]))
        // Again is fine.
        try LiveStorage.prepare(directory: folder)
    }

    /// Five minutes until the person picks another: few Face IDs, and still shut when a phone is put down.
    @Test func theAppLocksAfterFiveMinutesUnlessAnotherIsPicked() {
        #expect(LockDelay.standard == .fiveMinutes)
        #expect(LockDelay.standard.seconds == 300)
    }
}

/// Wallets found on the phone from before: what is read from their keys, and the way back into the app.
@MainActor
struct FoundWalletTests {
    private static let secret = WalletSecret(
        phrase: "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about", passphrase: nil
    )

    @Test(arguments: AddressScheme.allCases)
    func theAddressTypeAndNetworkAreReadFromTheKeys(scheme: AddressScheme) throws {
        let main = try WalletEngine.publicKeys(of: Self.secret, network: .bitcoin, scheme: scheme)
        #expect(main.scheme == scheme && main.network == .bitcoin)
        let test = try WalletEngine.publicKeys(of: Self.secret, network: .signet, scheme: scheme)
        #expect(test.scheme == scheme && test.network == .signet)
    }

    @Test func theFirstAddressIsMadeFromThePublicKeysAlone() throws {
        let keys = try WalletEngine.publicKeys(of: Self.secret, network: .bitcoin, scheme: .bip84)
        #expect(try WalletEngine.firstAddress(of: keys, network: .bitcoin) == "bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu")
    }

    @Test func aWalletBroughtBackNeedsOnlyTheSecurityStepsThatAreLeft() {
        func plan(_ security: SecuritySetup) -> OnboardingPlan {
            OnboardingPlan(branch: .restoreFound, backupMethod: .iCloud, security: security)
        }
        // Nothing left to ask: the wallets are made at once.
        #expect(plan(.alreadySetUp).next(after: .getStarted) == nil)
        // A fresh install: the PIN and Face ID first, and then nothing more to ask.
        let fresh = plan(.firstUse)
        #expect(fresh.path == [.getStarted, .pin, .pinConfirm, .faceID])
        #expect(fresh.next(after: .getStarted) == .pin)
        #expect(fresh.next(after: .faceID) == nil)
    }

    @Test func theSamplesAreOfferedWhileTheSwitchIsOn() {
        #expect(MockWalletRepository().foundWallets() == (DevSettings.mockFoundWallets ? FoundWallet.samples : []))
    }
}

/// The same phrase imported again after a reinstall leaves two copies of its keys: it is offered once.
@MainActor
struct FoundWalletDuplicateTests {
    private func found(_ id: String, _ name: String) -> FoundWallet {
        FoundWallet(id: id, name: name, detail: "tb1q...0q2r", appearance: .newWallet)
    }

    @Test func aCopyOfTheSameAddressIsOfferedOnceAndTheNamedOneStays() {
        let unique = FoundWallet.unique([
            (found("a", "Wallet 0q2r"), "tb1qsame", false),
            (found("b", "Personal"), "tb1qsame", true),
            (found("c", "Wallet 0q2r"), "tb1qsame", false),
            (found("d", "Wallet t482"), "tb1qother", false)
        ])
        #expect(unique.map(\.id) == ["b", "d"])
    }

    /// A name the app made up and saved when it brought a wallet back is not a name the person gave it.
    @Test func aMadeUpNameIsToldFromAChosenOne() {
        #expect(FoundWallet.generatedName(for: "tb1qexample0q2r") == "Wallet 0q2r")
    }

    @Test func withNoneNamedTheFirstStays() {
        let unique = FoundWallet.unique([(found("a", "x"), "tb1q1", false), (found("b", "y"), "tb1q1", false)])
        #expect(unique.map(\.id) == ["a"])
    }
}

/// Which addresses the wallet knows as its own: an earlier receiving address keeps being recognised after a newer one is handed out.
@MainActor
struct OwnAddressTests {
    private nonisolated static let abandon = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"

    @Test func everyAddressTheWalletMayHaveHandedOutIsItsOwn() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true).appendingPathComponent("wallet.sqlite")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let keys = try WalletEngine.publicKeys(of: WalletSecret(phrase: Self.abandon, passphrase: nil), network: .bitcoin, scheme: .bip84)
        let engine = try WalletEngine(publicKeys: keys, network: .bitcoin, scheme: .bip84, databaseURL: file)
        let reference = try BitcoinDevKit.Wallet(
            descriptor: Descriptor(descriptor: keys.receiving, networkKind: .main),
            changeDescriptor: Descriptor(descriptor: keys.change, networkKind: .main),
            network: .bitcoin,
            persister: Persister.newInMemory()
        )
        for index in [0, 1, 5, 12, 24] as [UInt32] {
            let address = reference.peekAddress(keychain: .external, index: index).address.description
            #expect(engine.ownsAddress(address), "index \(index)")
            #expect(engine.ownsAddress(address.uppercased()), "index \(index) in capitals")
            #expect(engine.ownsAddress("bitcoin:\(address)?amount=0.1"), "index \(index) as a payment link")
        }
        #expect(!engine.ownsAddress("bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4"))
    }
}
