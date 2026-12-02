//
//  FaceIDView.swift
//  Glid
//

import SwiftUI

/// Offers to unlock the app with Face ID, or Touch ID on a phone that has that instead. Enable asks the phone for it once, to show
/// it works, and the step ends if it does; Not now ends it too. The picture is the Face ID one or the fingerprint, to match.
struct FaceIDView: View {
    let onEnable: () -> Void
    let onSkip: () -> Void
    @Environment(\.isShortScreen) private var isShort

    /// What the phone calls it, in the lower case the headings use.
    private var name: String { AppLock.shared.biometricName.lowercased() }
    private var isTouchID: Bool { AppLock.shared.usesTouchID }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                StepHeading(
                    title: "Unlock with \(name)",
                    message: isTouchID
                        ? "Open your wallet and approve sends with a touch. Your PIN still works as a backup."
                        : "Open your wallet and approve sends with a glance. Your PIN still works as a backup."
                )

                // Centred in the room between the heading and the buttons.
                Spacer(minLength: 0)
                Image(isTouchID ? "TouchIDFingerprint" : "FaceIDFrame")
                    .accessibilityHidden(true)
                    .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            }
            .stepContent()

            VStack(spacing: UISettings.spacingSmall) {
                PillButton("Enable \(name)", style: .black, size: .large, action: onEnable)
                    .stepContent()
                TextButton("Not now", action: onSkip)
                    .stepContent()
            }
            .padding(.bottom, StepLayout.bottomInset(isShort: isShort))
        }
    }
}
