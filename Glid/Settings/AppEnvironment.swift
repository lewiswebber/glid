//
//  AppEnvironment.swift
//  Glid
//

import Foundation

/// What the app runs on: the sample data, to design screens with; signet, whose coins have no value, to test real wallets with; or
/// mainnet, the real Bitcoin network. `DevSettings.environment` is the one in use, and `DevSettings.dataSource` and `network` follow from
/// it. A release build is always mainnet, so neither the mock nor the test network can ship; a debug build runs the one chosen in Xcode,
/// never on the phone.
enum AppEnvironment: Equatable {
    case mock
    case signet
    case mainnet

    /// What is used: always mainnet in a release build, whatever was chosen, and the choice in a debug build.
    static func resolved(chosen: AppEnvironment, isDebugBuild: Bool) -> AppEnvironment {
        isDebugBuild ? chosen : .mainnet
    }

    /// Where the wallets come from: the mock's samples, or the real wallets on this device.
    var dataSource: DevSettings.DataSource {
        self == .mock ? .mock : .live
    }

    /// The network wallets are made on. The mock has none of its own and keeps signet's, as it always had (its made-up addresses and
    /// the checks on them).
    var network: BitcoinNetwork {
        self == .mainnet ? .bitcoin : .signet
    }
}
