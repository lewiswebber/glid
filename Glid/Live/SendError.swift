//
//  SendError.swift
//  Glid
//

import Foundation

/// Why a payment couldn't be prepared or sent, in words for the person, with no jargon.
nonisolated enum SendError: Error {
    case invalidAddress
    case tooSmall
    /// The fee would be more than the amount sent.
    case feeTooHigh
    case notEnoughFunds
    /// The balance is more than what can be spent, because some of it hasn't confirmed yet.
    case balanceStillArriving
    case unreachable
    case rejected
    /// The network refused it because what it spends has been spent already (or is being by another payment): what the wallet knows is
    /// behind, as a payment just sent hasn't been seen to leave yet, or a refresh didn't get through.
    case outOfDate
    /// The network refused it for a fee too low for it just now.
    case feeTooLow
    case failed

    /// How the toast that says it looks: what the person can put right (the amount, the wait) is a warning, the rest an error.
    var toastKind: ToastKind {
        switch self {
        case .tooSmall, .feeTooHigh, .notEnoughFunds, .balanceStillArriving, .outOfDate, .feeTooLow: .warning
        case .invalidAddress, .unreachable, .rejected, .failed: .error
        }
    }

    var message: String {
        switch self {
        case .invalidAddress: "This address isn't valid."
        case .tooSmall: "This amount is too small to send."
        case .feeTooHigh: "The network fee would be more than the amount. Send more, or try again when fees are lower."
        case .notEnoughFunds: "Not enough balance"
        case .balanceStillArriving: "Your balance is still arriving. Try again once it has arrived."
        case .unreachable:
            ChainServers.isBusyNow
                ? "The Bitcoin network is busy right now. Try again in a bit."
                : "Couldn't reach the Bitcoin network. Try again in a moment."
        case .rejected: "The network didn't accept this payment. Try again in a moment."
        case .outOfDate: "Your balance is out of date. Pull down to refresh it, then try again."
        case .feeTooLow: "The fee was too low for the network just now. Try again in a moment."
        case .failed: "Something went wrong. Try again."
        }
    }
}
