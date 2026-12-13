//
//  LoadingStages.swift
//  Glid
//

import SwiftUI

/// What a long wait says, and when. A wait with no end in sight (looking for an imported wallet, setting one up) must never sit on
/// one line: the words change as it goes on, so nobody thinks it has stopped, and say more the longer it takes. The first stage is
/// the words it opens with; each later one starts `after` seconds from the start of the wait and stays until the next. Nobody panics
/// in the first seconds, so the first change comes late. Every message after the first ends in three dots that appear one by one
/// (`LoadingProgressView`), so a line is seen to be alive: those have no full stop of their own.
struct LoadingStages {
    struct Stage {
        /// Seconds from the start of the wait.
        let after: Double
        let message: LocalizedStringKey
    }

    let stages: [Stage]

    /// The words of a stage, the last one for any stage past the end.
    func message(at stage: Int) -> LocalizedStringKey {
        stages[min(max(stage, 0), stages.count - 1)].message
    }

    /// Moves `stage` on to each stage at its time, from now. Run it in a `.task`, which cancels it when the wait ends.
    func advance(_ stage: Binding<Int>) async {
        stage.wrappedValue = 0
        var elapsed = 0.0
        for (index, next) in stages.enumerated().dropFirst() {
            try? await Task.sleep(for: .seconds(next.after - elapsed))
            guard !Task.isCancelled else { return }
            elapsed = next.after
            stage.wrappedValue = index
        }
    }

    /// Looking for an imported (or restored) wallet. The search gives up after `WalletImporter`'s overall limit (150 seconds), and
    /// the last words come in before it, saying that it may.
    static let lookingForWallet = LoadingStages(stages: [
        Stage(after: 0, message: "Looking for your wallet. This can take a minute."),
        Stage(after: 10, message: "Still looking for your wallet"),
        Stage(after: 30, message: "Still working. The network is slow right now, so this is taking longer than usual"),
        Stage(after: 60, message: "Still going. A wallet with many transactions can take a couple of minutes. Please keep Glid open"),
        Stage(after: 100, message: "Still trying. If the network doesn't answer soon, you can try again in a few minutes")
    ])

    /// A wallet just made or brought back, scanned for the first time. It carries on in the background if it isn't done, and the
    /// balance shows when it is, so its last words say that instead of a failure.
    static let settingUpWallet = LoadingStages(stages: [
        Stage(after: 0, message: "Setting up your wallet. This can take a minute."),
        Stage(after: 10, message: "Still setting up your wallet"),
        Stage(after: 30, message: "Still working. The network is slow right now, so this is taking longer than usual"),
        Stage(after: 60, message: "Still going. A wallet with many transactions can take a couple of minutes. Please keep Glid open"),
        Stage(after: 100, message: "Still trying. This is taking a while, and your balance will show up as soon as it's done")
    ])
}
