//
//  AddressUsageTests.swift
//  GlidTests
//

import Foundation
import Testing
@testable import Glid

/// What the import reads from a server's `/address/<address>` answer, which decides the address type of an imported wallet.
struct AddressUsageTests {
    private func answer(funded: Int64, spent: Int64, txs: Int, memFunded: Int64 = 0, memSpent: Int64 = 0, memTxs: Int = 0) -> Data {
        Data("""
        {"address":"bc1qexample",
         "chain_stats":{"funded_txo_count":1,"funded_txo_sum":\(funded),"spent_txo_count":0,"spent_txo_sum":\(spent),"tx_count":\(txs)},
         "mempool_stats":{"funded_txo_count":0,"funded_txo_sum":\(memFunded),"spent_txo_count":0,"spent_txo_sum":\(memSpent),"tx_count":\(memTxs)}}
        """.utf8)
    }

    @Test func anAddressNeverUsedIsEmptyAndUnused() {
        #expect(AddressUsage(json: answer(funded: 0, spent: 0, txs: 0)) == AddressUsage(sats: 0, isUsed: false))
    }

    @Test func aSpentAddressHasHistoryButNoMoney() {
        #expect(AddressUsage(json: answer(funded: 50_000, spent: 50_000, txs: 2)) == AddressUsage(sats: 0, isUsed: true))
    }

    @Test func moneyHeldIsWhatCameInLessWhatWentOut() {
        #expect(AddressUsage(json: answer(funded: 80_000, spent: 30_000, txs: 3)) == AddressUsage(sats: 50_000, isUsed: true))
    }

    @Test func aPaymentStillWaitingCountsAsUsedAndAsMoney() {
        #expect(AddressUsage(json: answer(funded: 0, spent: 0, txs: 0, memFunded: 10_000, memTxs: 1)) == AddressUsage(sats: 10_000, isUsed: true))
    }

    @Test func aWaitingSpendCannotMakeTheBalanceNegative() {
        #expect(AddressUsage(json: answer(funded: 1_000, spent: 0, txs: 1, memSpent: 5_000, memTxs: 1))?.sats == 0)
    }

    @Test func somethingThatIsNotAnAnswerIsRefused() {
        #expect(AddressUsage(json: Data("<html>Too many requests</html>".utf8)) == nil)
        #expect(AddressUsage(json: Data("{}".utf8)) == nil)
    }

    @Test func aBusyServerIsToldApartFromASlowOne() {
        #expect(ChainServers.isBusy(HTTPStatusError(status: 429)))
        #expect(ChainServers.isBusy(HTTPStatusError(status: 503)))
        #expect(!ChainServers.isBusy(HTTPStatusError(status: 404)))
        #expect(!ChainServers.isBusy(URLError(.timedOut)))
    }
}
