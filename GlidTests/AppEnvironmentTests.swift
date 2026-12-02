//
//  AppEnvironmentTests.swift
//  GlidTests
//

import CloudKit
import Foundation
import Testing
@testable import Glid

/// Which environment the app runs on, and that each network's data is kept apart from the others'.
@MainActor
struct AppEnvironmentTests {
    private static let all: [AppEnvironment] = [.mock, .signet, .mainnet]

    @Test func aReleaseBuildIsAlwaysMainnet() {
        for chosen in Self.all {
            #expect(AppEnvironment.resolved(chosen: chosen, isDebugBuild: false) == .mainnet)
        }
    }

    @Test func aDebugBuildRunsWhatWasChosen() {
        for chosen in Self.all {
            #expect(AppEnvironment.resolved(chosen: chosen, isDebugBuild: true) == chosen)
        }
    }

    @Test func eachEnvironmentHasItsDataSourceAndNetwork() {
        #expect(AppEnvironment.mock.dataSource == .mock)
        #expect(AppEnvironment.signet.dataSource == .live && AppEnvironment.signet.network == .signet)
        #expect(AppEnvironment.mainnet.dataSource == .live && AppEnvironment.mainnet.network == .bitcoin)
        // The mock keeps signet's network, as it always had.
        #expect(AppEnvironment.mock.network == .signet)
    }

    @Test func eachNetworkKeepsItsKeysAndRecordsApart() {
        #expect(KeyStore.serviceName(for: .signet) != KeyStore.serviceName(for: .bitcoin))
        #expect(LiveStorage.directoryName(for: .signet) != LiveStorage.directoryName(for: .bitcoin))
        // Signet keeps the names the first wallets were made under, so they are still found.
        #expect(KeyStore.serviceName(for: .signet).hasSuffix(".wallet-secret"))
        #expect(LiveStorage.directoryName(for: .signet) == "Glid/live")
        #expect(KeyStore.serviceName(for: .bitcoin).hasSuffix(".wallet-secret.mainnet"))
        #expect(LiveStorage.directoryName(for: .bitcoin) == "Glid/live-mainnet")
    }

    @Test func aBackupRecordSaysWhichNetworkItIsFor() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        for network in [BitcoinNetwork.signet, .bitcoin] {
            let record = CloudKitBackupStore.makeRecord(id: "a", walletName: "A", payload: Data([1]), date: date, network: network)
            #expect(CloudKitBackupStore.network(of: record) == network)
        }
    }

    /// A backup made before the field was kept was made on signet, the only network then; and a value that isn't one of ours is no network
    /// to restore on, so it counts as signet too, and never shows in a mainnet list.
    @Test func aBackupWithNoNetworkOrOneWeDontKnowIsSignet() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let record = CloudKitBackupStore.makeRecord(id: "a", walletName: "A", payload: Data([1]), date: date, network: .bitcoin)
        record["network"] = nil
        #expect(CloudKitBackupStore.network(of: record) == .signet)
        record["network"] = "a-network-from-the-future" as CKRecordValue
        #expect(CloudKitBackupStore.network(of: record) == .signet)
        record["network"] = 5 as CKRecordValue
        #expect(CloudKitBackupStore.network(of: record) == .signet)
    }
}
