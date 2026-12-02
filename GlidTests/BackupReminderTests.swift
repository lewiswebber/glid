//
//  BackupReminderTests.swift
//  GlidTests
//

import Foundation
import Testing
@testable import Glid

/// When a wallet is reminded to back up to iCloud: money has to arrive, and the wallet has no backup, the person hasn't asked not to be
/// reminded, and it has been a day since the last time.
@MainActor
struct BackupReminderTests {
    private func wallet(hasSynced: Bool = true, transactions: [WalletTransaction] = []) -> Wallet {
        Wallet(
            id: "w", name: "Test", address: "address", theme: Theme.all[0], variant: Theme.all[0].variants[0],
            balanceUSD: 0, balanceBTC: 0, transactions: transactions, hasSynced: hasSynced
        )
    }

    private func transaction(
        _ id: String,
        _ kind: WalletTransaction.Kind,
        status: WalletTransaction.Status = .completed
    ) -> WalletTransaction {
        WalletTransaction(id: id, kind: kind, address: "address", date: .now, amountUSD: 1, status: status)
    }

    @Test func moneyThatArrivesIsNoted() {
        let wallet = wallet()
        wallet.setTransactions([transaction("a", .received)])
        #expect(wallet.hasUnseenReceipt)
        wallet.takeReceipt()
        #expect(!wallet.hasUnseenReceipt)
    }

    @Test func moneyStillOnItsWayIsPendingAndMoneyInABlockIsNot() {
        let coming = wallet()
        coming.setTransactions([transaction("a", .received, status: .pending)])
        #expect(coming.unseenReceiptIsPending)

        let arrived = wallet()
        arrived.setTransactions([transaction("a", .received, status: .completed)])
        #expect(!arrived.unseenReceiptIsPending)

        // One that is in a block among them makes it "received".
        let both = wallet()
        both.setTransactions([transaction("a", .received, status: .pending), transaction("b", .received, status: .completed)])
        #expect(!both.unseenReceiptIsPending)
    }

    /// A reminder that waited for its wallet to be on screen says so by how long ago the money was noticed, and not by when it is shown.
    @Test func theTimeTheMoneyWasNoticedIsKeptUntilItIsTaken() {
        let wallet = wallet()
        #expect(wallet.unseenReceiptSince == nil)
        wallet.setTransactions([transaction("a", .received, status: .pending)])
        let noticed = wallet.unseenReceiptSince
        #expect(noticed != nil)
        // More arriving later doesn't move it.
        wallet.setTransactions([transaction("a", .received, status: .pending), transaction("b", .received, status: .pending)])
        #expect(wallet.unseenReceiptSince == noticed)
        wallet.takeReceipt()
        #expect(wallet.unseenReceiptSince == nil)
    }

    @Test func aPaymentSentIsNotMoneyArriving() {
        let wallet = wallet()
        wallet.setTransactions([transaction("a", .sent)])
        #expect(!wallet.hasUnseenReceipt)
    }

    @Test func theSameHistoryAgainIsNotMoneyArriving() {
        let wallet = wallet(transactions: [transaction("a", .received)])
        wallet.setTransactions([transaction("a", .received)])
        #expect(!wallet.hasUnseenReceipt)
    }

    @Test func aFirstSyncFindsHistoryNotArrivals() {
        let wallet = wallet(hasSynced: false)
        wallet.setTransactions([transaction("a", .received), transaction("b", .received)])
        #expect(!wallet.hasUnseenReceipt)
    }

    @Test func aWalletWithNoBackupIsDue() {
        #expect(wallet().isDueBackupReminder())
    }

    @Test func aWalletWithABackupIsNotDue() {
        let wallet = wallet()
        wallet.backupDate = .now
        #expect(!wallet.isDueBackupReminder())
    }

    @Test func aWalletTheyAskedNotToRemindAboutIsNotDue() {
        let wallet = wallet()
        wallet.remindsToBackUp = false
        #expect(!wallet.isDueBackupReminder())
    }

    @Test func itComesOnceADay() {
        let wallet = wallet()
        let reminded = Date(timeIntervalSince1970: 1_000_000)
        wallet.lastBackupReminder = reminded
        #expect(!wallet.isDueBackupReminder(at: reminded.addingTimeInterval(Wallet.backupReminderGap - 60)))
        #expect(wallet.isDueBackupReminder(at: reminded.addingTimeInterval(Wallet.backupReminderGap)))
    }

    @Test func theChoiceIsKeptInTheRecordAndOlderRecordsRemind() throws {
        var record = WalletRecord(
            id: "w", name: "Test", themeID: "t", variantID: "v", network: .signet, scheme: .bip84, createdAt: .now
        )
        record.remindsToBackUp = false
        let saved = try JSONEncoder().encode(record)
        #expect(try JSONDecoder().decode(WalletRecord.self, from: saved).remindsToBackUp == false)

        // A record from before the reminder has neither field.
        var older = try #require(JSONSerialization.jsonObject(with: saved) as? [String: Any])
        older["remindsToBackUp"] = nil
        older["lastBackupReminder"] = nil
        let olderData = try JSONSerialization.data(withJSONObject: older)
        let decoded = try JSONDecoder().decode(WalletRecord.self, from: olderData)
        #expect(decoded.remindsToBackUp)
        #expect(decoded.lastBackupReminder == nil)
    }
}
