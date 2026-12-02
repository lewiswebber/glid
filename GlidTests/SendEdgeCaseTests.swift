//
//  SendEdgeCaseTests.swift
//  GlidTests
//

import BitcoinDevKit
import Foundation
import Testing
@testable import Glid

/// The payments that go wrong at the edges (the whole balance, dust, a fee over the amount, money that hasn't arrived), built with no
/// network: the wallet is told of coins by hand (`WalletEngine.applyUnconfirmed`), the way it would learn of them from a server.
///
/// Coins are paid to the wallet's change addresses, as the wallet may spend its own change before it confirms; a coin on its way in to
/// a receiving address may not be spent yet.
@MainActor
struct SendEdgeCaseTests {
    private static let secret = WalletSecret(
        phrase: "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about", passphrase: nil
    )
    private static let destination = "bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu"

    private struct Coin {
        let sats: UInt64
        var keychain: KeychainKind = .internal
    }

    /// A wallet that has been told of `coins`, and the folder its file is in (to remove).
    private func wallet(holding coins: [Coin]) throws -> (engine: WalletEngine, folder: URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let keys = try WalletEngine.publicKeys(of: Self.secret, network: .bitcoin, scheme: .bip84)
        let engine = try WalletEngine(
            publicKeys: keys, network: .bitcoin, scheme: .bip84, databaseURL: folder.appendingPathComponent("wallet.sqlite")
        )

        // Only to read the wallet's own scripts: the engine's wallet can't be asked for them as the test needs.
        let addresses = try BitcoinDevKit.Wallet(
            descriptor: Descriptor(descriptor: keys.receiving, networkKind: .main),
            changeDescriptor: Descriptor(descriptor: keys.change, networkKind: .main),
            network: .bitcoin,
            persister: Persister.newInMemory()
        )
        let transactions = try coins.enumerated().map { index, coin in
            let script = addresses.peekAddress(keychain: coin.keychain, index: UInt32(index)).address.scriptPubkey().toBytes()
            return UnconfirmedTx(tx: try funding(paying: script, sats: coin.sats, seed: UInt8(index + 1)), lastSeen: 1_700_000_000)
        }
        engine.applyUnconfirmed(transactions)
        return (engine, folder)
    }

    /// A transaction that pays `script`, made by hand: one input that spends nothing real (`seed` makes each one different), one output.
    private func funding(paying script: Data, sats: UInt64, seed: UInt8) throws -> BitcoinDevKit.Transaction {
        var bytes = Data([0x02, 0x00, 0x00, 0x00, 0x01])
        bytes += Data(repeating: seed, count: 32) + Data([0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0x01])
        bytes += withUnsafeBytes(of: sats.littleEndian) { Data($0) }
        bytes += Data([UInt8(script.count)]) + script + Data([0x00, 0x00, 0x00, 0x00])
        return try Transaction(transactionBytes: bytes)
    }

    // MARK: What is sent

    @Test func aPaymentSendsWhatWasAskedAndTheFeeIsAsEstimated() throws {
        let (engine, folder) = try wallet(holding: [Coin(sats: 100_000)])
        defer { try? FileManager.default.removeItem(at: folder) }

        let payment = try engine.prepareSend(to: Self.destination, amountSats: 40_000, satsPerVByte: 2)
        #expect(payment.amountSats == 40_000)
        expectEstimate(
            FeeEstimator(satsPerVByte: 2, coins: engine.spendableCoinSats()).feeBTC(forAmountBTC: Decimal(string: "0.0004")),
            matches: payment, satsPerVByte: 2
        )
    }

    /// The fee shown while typing is worked out from the coins before the payment is built. It rounds each part up to whole bytes, so it is
    /// never less than what the built payment pays, and over by less than one byte's worth.
    private func expectEstimate(_ estimate: Decimal, matches payment: PreparedSend, satsPerVByte: UInt64) {
        let shown = NSDecimalNumber(decimal: estimate * 100_000_000).uint64Value
        #expect(shown >= payment.feeSats)
        #expect(shown - payment.feeSats <= satsPerVByte)
    }

    @Test func theWholeBalanceSendsEverythingLessTheFee() throws {
        let (engine, folder) = try wallet(holding: [Coin(sats: 60_000), Coin(sats: 40_000)])
        defer { try? FileManager.default.removeItem(at: folder) }

        let payment = try engine.prepareSend(to: Self.destination, amountSats: nil, satsPerVByte: 2)
        // Nothing is left behind: what is sent and the fee are all of it, with no change.
        #expect(payment.amountSats + payment.feeSats == 100_000)
        #expect(payment.feeSats > 0)
        expectEstimate(
            FeeEstimator(satsPerVByte: 2, coins: engine.spendableCoinSats()).feeBTC(forAmountBTC: nil),
            matches: payment, satsPerVByte: 2
        )
    }

    @Test func manySmallCoinsPayMoreThanOneBigOne() throws {
        let (few, fewFolder) = try wallet(holding: [Coin(sats: 100_000)])
        let (many, manyFolder) = try wallet(holding: Array(repeating: Coin(sats: 10_000), count: 10))
        defer {
            try? FileManager.default.removeItem(at: fewFolder)
            try? FileManager.default.removeItem(at: manyFolder)
        }

        let one = try few.prepareSend(to: Self.destination, amountSats: nil, satsPerVByte: 5)
        let ten = try many.prepareSend(to: Self.destination, amountSats: nil, satsPerVByte: 5)
        #expect(ten.feeSats > one.feeSats)
        #expect(ten.amountSats + ten.feeSats == 100_000)
    }

    @Test func onlyWhatCanBeSpentIsSent() throws {
        // A coin on its way in to a receiving address can still be replaced, so the whole balance leaves it behind.
        let (engine, folder) = try wallet(holding: [Coin(sats: 50_000), Coin(sats: 30_000, keychain: .external)])
        defer { try? FileManager.default.removeItem(at: folder) }

        let payment = try engine.prepareSend(to: Self.destination, amountSats: nil, satsPerVByte: 2)
        #expect(payment.amountSats + payment.feeSats == 50_000)
    }

    // MARK: The dollar cap

    @Test func aBusyRateIsLoweredSoTheFeeStaysUnderTheCap() throws {
        let (engine, folder) = try wallet(holding: [Coin(sats: 100_000)])
        defer { try? FileManager.default.removeItem(at: folder) }

        // 50 a byte would be about 7,000 sats; the cap allows 1,000.
        let uncapped = try engine.prepareSend(to: Self.destination, amountSats: 40_000, satsPerVByte: 50)
        let capped = try engine.prepareSend(to: Self.destination, amountSats: 40_000, satsPerVByte: 50, maxFeeSats: 1_000)
        #expect(uncapped.feeSats > 5_000)
        #expect(capped.feeSats <= 1_000)
        #expect(capped.feeSats > 0)
        #expect(capped.amountSats == 40_000)
    }

    @Test func aPaymentUnderTheCapIsNotTouched() throws {
        let (engine, folder) = try wallet(holding: [Coin(sats: 100_000)])
        defer { try? FileManager.default.removeItem(at: folder) }

        let plain = try engine.prepareSend(to: Self.destination, amountSats: 40_000, satsPerVByte: 3)
        let capped = try engine.prepareSend(to: Self.destination, amountSats: 40_000, satsPerVByte: 3, maxFeeSats: 1_000)
        #expect(plain.feeSats == capped.feeSats)
    }

    @Test func aBigPaymentGetsALowerRateForTheSameCap() throws {
        let (engine, folder) = try wallet(holding: Array(repeating: Coin(sats: 10_000), count: 10))
        defer { try? FileManager.default.removeItem(at: folder) }

        // Ten coins are about 720 bytes: only 1 a byte fits under 1,000 sats.
        let capped = try engine.prepareSend(to: Self.destination, amountSats: nil, satsPerVByte: 50, maxFeeSats: 1_000)
        #expect(capped.feeSats <= 1_000)
        #expect(capped.amountSats + capped.feeSats == 100_000)
    }

    @Test func theRateNeverGoesUnderOneToMeetTheCap() throws {
        let (engine, folder) = try wallet(holding: [Coin(sats: 100_000)])
        defer { try? FileManager.default.removeItem(at: folder) }

        // A cap under what 1 a byte costs: the payment still goes, at 1 a byte (about 141 sats).
        let payment = try engine.prepareSend(to: Self.destination, amountSats: 40_000, satsPerVByte: 50, maxFeeSats: 10)
        #expect(payment.feeSats > 100 && payment.feeSats < 200)
    }

    // MARK: What is turned back

    @Test func dustIsTooSmallToSend() throws {
        let (engine, folder) = try wallet(holding: [Coin(sats: 100_000)])
        defer { try? FileManager.default.removeItem(at: folder) }

        #expect(throws: SendError.tooSmall) { try engine.prepareSend(to: Self.destination, amountSats: 100, satsPerVByte: 2) }
    }

    @Test func moreThanTheBalanceIsNotEnoughFunds() throws {
        let (engine, folder) = try wallet(holding: [Coin(sats: 100_000)])
        defer { try? FileManager.default.removeItem(at: folder) }

        #expect(throws: SendError.notEnoughFunds) { try engine.prepareSend(to: Self.destination, amountSats: 150_000, satsPerVByte: 2) }
    }

    /// The balance itself can't be sent by amount: the fee has to come out of something.
    @Test func exactlyTheBalanceLeavesNothingForTheFee() throws {
        let (engine, folder) = try wallet(holding: [Coin(sats: 100_000)])
        defer { try? FileManager.default.removeItem(at: folder) }

        #expect(throws: SendError.notEnoughFunds) { try engine.prepareSend(to: Self.destination, amountSats: 100_000, satsPerVByte: 2) }
    }

    @Test func aFeeOverHalfTheCoinTakesMoreThanItSends() throws {
        // 1,000 sats at 5 a byte: about 550 in fees, 450 sent.
        let (engine, folder) = try wallet(holding: [Coin(sats: 1_000)])
        defer { try? FileManager.default.removeItem(at: folder) }

        #expect(throws: SendError.feeTooHigh) { try engine.prepareSend(to: Self.destination, amountSats: nil, satsPerVByte: 5) }
    }

    @Test func aFeeOverTheCoinIsNotEnoughFunds() throws {
        let (engine, folder) = try wallet(holding: [Coin(sats: 1_000)])
        defer { try? FileManager.default.removeItem(at: folder) }

        #expect(throws: SendError.notEnoughFunds) { try engine.prepareSend(to: Self.destination, amountSats: nil, satsPerVByte: 100) }
    }

    @Test func anEmptyWalletHasNothingToSend() throws {
        let (engine, folder) = try wallet(holding: [])
        defer { try? FileManager.default.removeItem(at: folder) }

        #expect(throws: SendError.notEnoughFunds) { try engine.prepareSend(to: Self.destination, amountSats: 10_000, satsPerVByte: 2) }
        #expect(throws: SendError.notEnoughFunds) { try engine.prepareSend(to: Self.destination, amountSats: nil, satsPerVByte: 2) }
    }

    @Test func moneyStillArrivingIsToldApartFromNoMoney() throws {
        let (engine, folder) = try wallet(holding: [Coin(sats: 50_000, keychain: .external)])
        defer { try? FileManager.default.removeItem(at: folder) }

        #expect(throws: SendError.balanceStillArriving) { try engine.prepareSend(to: Self.destination, amountSats: 10_000, satsPerVByte: 2) }
        #expect(engine.balanceBTC == 0)
    }

    @Test(arguments: [
        "not an address",
        "",
        // A test network's address, to a wallet on the real one.
        "tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx"
    ])
    func anAddressThatIsNotThisNetworksIsInvalid(address: String) throws {
        let (engine, folder) = try wallet(holding: [Coin(sats: 100_000)])
        defer { try? FileManager.default.removeItem(at: folder) }

        #expect(throws: SendError.invalidAddress) { try engine.prepareSend(to: address, amountSats: 10_000, satsPerVByte: 2) }
    }
}
