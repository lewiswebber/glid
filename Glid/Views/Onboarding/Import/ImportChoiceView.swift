//
//  ImportChoiceView.swift
//  Glid
//

import SwiftUI

/// Asks where the wallet to import comes from: an iCloud backup, or its recovery phrase typed in.
struct ImportChoiceView: View {
    let onICloud: () -> Void
    let onPhrase: () -> Void

    var body: some View {
        OnboardingChoiceView(
            headline: "Import your wallet",
            message: "Bring back a wallet you backed up before. Restore it from your iCloud backup, or enter its recovery phrase.",
            primaryTitle: "Import from iCloud",
            primaryIcon: .apple,
            onPrimary: onICloud,
            secondaryTitle: "Enter recovery phrase",
            onSecondary: onPhrase
        )
    }
}
