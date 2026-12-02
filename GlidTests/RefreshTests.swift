//
//  RefreshTests.swift
//  GlidTests
//

import BitcoinDevKit
import Foundation
import Testing
@testable import Glid

/// Which wallets a refresh looks at (the public servers allow only so many requests an hour, so not all of them every time), and how a
/// server that is too busy is told from one that is slow.
@MainActor
struct RefreshTests {
    @Test func beforeTheScreenSaysWhichIsShownEveryWalletIsRefreshed() {
        let store = WalletStore(repository: MockWalletRepository())
        #expect(store.walletsToRefresh().map(\.id) == store.wallets.map(\.id))
    }

    @Test func onlyTheWalletOnScreenIsRefreshed() throws {
        let store = WalletStore(repository: MockWalletRepository())
        let shown = try #require(store.wallets.last)
        store.focus(on: shown.id)
        #expect(store.walletsToRefresh().map(\.id) == [shown.id])
    }

    @Test func aWalletNotYetSyncedWaitsUntilItIsOnScreen() throws {
        let store = WalletStore(repository: MockWalletRepository())
        let shown = try #require(store.wallets.first)
        let unsynced = try #require(store.wallets.last)
        unsynced.hasSynced = false
        store.focus(on: shown.id)
        // Not looked at (its first scan is dozens of requests), so not waited for either.
        #expect(store.walletsToRefresh().map(\.id) == [shown.id])
        #expect(!store.hasUnsyncedWallets)
        // On screen, it is.
        store.focus(on: unsynced.id)
        #expect(store.walletsToRefresh().map(\.id) == [unsynced.id])
        #expect(store.hasUnsyncedWallets)
    }

    /// Ten wallets brought back at once were ten full scans: only the one being set up is looked at, whether or not the screen has said yet.
    @Test func ofWalletsBroughtBackOnlyTheOneBeingSetUpIsLookedAt() throws {
        let store = WalletStore(repository: MockWalletRepository())
        try store.restoreFoundWallets(FoundWallet.samples)
        let settingUp = try #require(store.setup?.walletID)
        #expect(store.walletsToRefresh().map(\.id) == [settingUp])
    }

    @Test func aRemovedWalletIsNotLookedAt() throws {
        let store = WalletStore(repository: MockWalletRepository())
        let shown = try #require(store.wallets.first)
        store.focus(on: shown.id)
        try store.removeWallet(shown)
        // Nothing on screen yet, until the screen says: every wallet that is left.
        #expect(store.walletsToRefresh().map(\.id) == store.wallets.map(\.id))
    }

    @Test func tooManyRequestsIsBusyAndAnythingElseIsNot() {
        #expect(ChainServers.isBusy(EsploraError.HttpResponse(status: 429, errorMessage: "Too Many Requests")))
        #expect(ChainServers.isBusy(EsploraError.HttpResponse(status: 503, errorMessage: "")))
        #expect(!ChainServers.isBusy(EsploraError.HttpResponse(status: 400, errorMessage: "bad transaction")))
        #expect(!ChainServers.isBusy(URLError(.timedOut)))
    }

    @Test func aBusyServerChangesWhatTheNetworkErrorsSay() {
        let url = "https://example.invalid/test"
        ChainServers.reportFailure(url, error: EsploraError.HttpResponse(status: 429, errorMessage: "Too Many Requests"))
        #expect(ChainServers.isBusyNow)
        #expect(SendError.unreachable.message.contains("busy"))
        #expect(ImportError.unreachable.message.contains("busy"))
        ChainServers.reportSuccess(url)
    }
}

/// What a network's "no" to a payment means for the person.
@MainActor
struct RefusalTests {
    @Test func aCoinSpentAlreadyMeansTheWalletIsBehind() {
        #expect(WalletEngine.refusal(for: "sendrawtransaction RPC error -25: bad-txns-inputs-missingorspent") == .outOfDate)
        #expect(WalletEngine.refusal(for: "txn-mempool-conflict") == .outOfDate)
    }

    @Test func aFeeThatIsTooLowIsSaidSo() {
        #expect(WalletEngine.refusal(for: "min relay fee not met, 100 < 141") == .feeTooLow)
        #expect(WalletEngine.refusal(for: "mempool min fee not met") == .feeTooLow)
    }

    @Test func dustIsTooSmall() {
        #expect(WalletEngine.refusal(for: "dust") == .tooSmall)
    }

    @Test func anythingElseIsOnlyANo() {
        #expect(WalletEngine.refusal(for: "something we have not seen") == .rejected)
    }
}
