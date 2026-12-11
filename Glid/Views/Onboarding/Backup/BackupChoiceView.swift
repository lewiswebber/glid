//
//  BackupChoiceView.swift
//  Glid
//

import SwiftUI

/// Asks how to back the wallet up: iCloud, encrypted with a password, which is the one to nudge people towards, or by
/// writing the recovery phrase down.
struct BackupChoiceView: View {
    let onICloud: () -> Void
    let onManual: () -> Void

    var body: some View {
        OnboardingChoiceView(
            headline: "Back up your wallet",
            message: "If you lose this phone, a backup is the only way back to your money. Keep your wallets in iCloud, locked with a password only you know. Or write down your recovery phrase.",
            primaryTitle: "Back up to iCloud",
            primaryIcon: .apple,
            onPrimary: onICloud,
            secondaryTitle: "Back up manually",
            onSecondary: onManual
        )
    }
}
