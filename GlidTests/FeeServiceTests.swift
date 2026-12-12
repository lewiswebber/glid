//
//  FeeServiceTests.swift
//  GlidTests
//

import Foundation
import Testing
@testable import Glid

/// Which fee rate is used when the servers answer, offline: only what is made of their answers.
struct FeeServiceTests {
    @Test func theLowerOfTwoAnswersIsUsed() {
        // As seen on signet: Blockstream asked for about 50, mempool.space and the blocks themselves for 1.
        #expect(FeeService.combined([48.5, 1.2], network: .signet) == 2)
        #expect(FeeService.combined([1.2, 48.5], network: .signet) == 2)
    }

    @Test func mainnetHasThreeServersAndSignetTwo() {
        #expect(BitcoinNetwork.bitcoin.esploraURLs == ["https://mempool.space/api", "https://blockstream.info/api", "https://mempool.emzy.de/api"])
        #expect(BitcoinNetwork.signet.esploraURLs.count == 2)
    }

    /// The lowest rate wins, so the community server's isn't asked: a wrong low one would make a payment too cheap to be picked up.
    @Test func feesAreAskedOfTheFirstTwoServersOnly() {
        #expect(FeeService.feeServers(for: .bitcoin) == ["https://mempool.space/api", "https://blockstream.info/api"])
        #expect(FeeService.feeServers(for: .signet).count == 2)
    }

    @Test func pricesFallBackToTheThirdServerAndNotToBlockstream() {
        // Blockstream has no price routes, and the third server gives the same prices as mempool.space.
        #expect(PriceService.servers == ["https://mempool.space/api", "https://mempool.emzy.de/api"])
    }

    @Test func oneAnswerIsUsedAsItIs() {
        #expect(FeeService.combined([7.0], network: .bitcoin) == 7)
    }

    @Test func aRateIsRoundedUpToAWholeSatoshi() {
        #expect(FeeService.combined([3.01], network: .bitcoin) == 4)
        #expect(FeeService.combined([3.0], network: .bitcoin) == 3)
    }

    @Test func theRateIsNeverLessThanOne() {
        #expect(FeeService.combined([0.2], network: .bitcoin) == 1)
        #expect(FeeService.combined([0.2, 5], network: .bitcoin) == 1)
    }

    @Test func theCeilingHoldsWhateverIsAsked() {
        #expect(FeeService.combined([10_000], network: .bitcoin) == FeeService.ceiling(for: .bitcoin))
        #expect(FeeService.combined([10_000, 20_000], network: .signet) == FeeService.ceiling(for: .signet))
        #expect(FeeService.combined([.greatestFiniteMagnitude], network: .bitcoin) == FeeService.ceiling(for: .bitcoin))
        #expect(FeeService.ceiling(for: .bitcoin) == 500 && FeeService.ceiling(for: .signet) == 100)
    }

    /// An answer that is not a rate must not be taken for a very cheap one, which would leave a payment stuck.
    @Test func answersThatAreNotRatesAreLeftOut() {
        #expect(FeeService.combined([0, 12], network: .bitcoin) == 12)
        #expect(FeeService.combined([-3, 12], network: .bitcoin) == 12)
        #expect(FeeService.combined([.nan, 12], network: .bitcoin) == 12)
        #expect(FeeService.combined([.infinity, 12], network: .bitcoin) == 12)
    }

    // MARK: The dollar cap

    @Test func aDollarIsAThousandSatsAtOneHundredThousandADollars() {
        #expect(FeeService.maxFeeUSD == 1)
        #expect(FeeService.maxFeeSats(usdPerBTC: 100_000) == 1_000)
        #expect(FeeService.maxFeeSats(usdPerBTC: 50_000) == 2_000)
        // No price to go by: no dollar cap (the ceiling still holds).
        #expect(FeeService.maxFeeSats(usdPerBTC: 0) == nil)
        // A price so high that a dollar is under a satoshi still allows one.
        #expect(FeeService.maxFeeSats(usdPerBTC: 1_000_000_000_000) == 1)
    }

    @Test func aRateThatKeepsTheFeeUnderTheCapIsLeftAlone() {
        #expect(FeeService.cappedRate(5, vbytes: 141, maxFeeSats: 1_000) == 5)
        #expect(FeeService.cappedRate(50, vbytes: 141, maxFeeSats: nil) == 50)
    }

    @Test func aRateThatWouldPassTheCapIsLowered() {
        // 141 bytes at 50 is 7,050 sats; 1,000 sats allows 7 a byte (987).
        #expect(FeeService.cappedRate(50, vbytes: 141, maxFeeSats: 1_000) == 7)
        // A bigger payment gets a lower rate for the same fee.
        #expect(FeeService.cappedRate(50, vbytes: 720, maxFeeSats: 1_000) == 1)
    }

    @Test func theRateNeverGoesBelowOneEvenWhenTheCapIsLower() {
        #expect(FeeService.cappedRate(50, vbytes: 141, maxFeeSats: 100) == 1)
    }

    @Test func theEstimatorHoldsTheCapToo() {
        let amount = Decimal(string: "0.0004")
        let busy = FeeEstimator(satsPerVByte: 50, coins: [100_000], maxFeeSats: 1_000)
        let capped = busy.feeBTC(forAmountBTC: amount)
        let shown = NSDecimalNumber(decimal: capped * 100_000_000).uint64Value
        #expect(shown <= 1_000)
        #expect(shown > 0)
        // Without a cap it is what the rate asks.
        let uncapped = FeeEstimator(satsPerVByte: 50, coins: [100_000]).feeBTC(forAmountBTC: amount)
        #expect(uncapped > capped)
    }

    @Test func nothingUsableMeansNoRate() {
        #expect(FeeService.combined([], network: .bitcoin) == nil)
        #expect(FeeService.combined([0, .nan, -1], network: .bitcoin) == nil)
    }
}
