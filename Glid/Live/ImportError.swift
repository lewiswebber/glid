//
//  ImportError.swift
//  Glid
//

import Foundation

/// Why a wallet couldn't be imported, in words for the person.
nonisolated enum ImportError: Error {
    case invalidPhrase
    case unreachable
    case alreadyImported
    case failed

    var toastKind: ToastKind {
        switch self {
        case .alreadyImported: .warning
        case .invalidPhrase, .unreachable, .failed: .error
        }
    }

    var message: String {
        switch self {
        case .invalidPhrase: "This isn't a valid recovery phrase. Check the words and their order."
        case .unreachable:
            ChainServers.isBusyNow
                ? "The Bitcoin network is busy right now. Try again in a bit."
                : "The Bitcoin network didn't answer in time. Wait a few minutes and try again."
        case .alreadyImported: "This wallet is already in Glid."
        case .failed: "Something went wrong. Try again."
        }
    }
}
