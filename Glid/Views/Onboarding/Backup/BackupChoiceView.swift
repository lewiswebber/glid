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
            message: "If you lose this phone, a backup is the only way back to your money. iCloud keeps an encrypted copy that only your password can open. Or write down your recovery phrase yourself.",
            primaryTitle: "Back up on iCloud",
            primaryIcon: .apple,
            onPrimary: onICloud,
            secondaryTitle: "Back up manually",
            onSecondary: onManual
        )
    }
}
