//
//  ImportBackupsView.swift
//  Glid
//

import SwiftUI

/// The wallet backups found in the person's iCloud, to pick one to restore. While they are being looked for it says so; when they can't
/// be (no iCloud, no connection) it says why and offers to try again; with none, it says so and offers to go back.
struct ImportBackupsView: View {
    /// What there is to show: the wait, the backups found (maybe none), or why they couldn't be looked for.
    enum Content {
        case loading
        case loaded([ICloudBackup])
        case failed(BackupStoreError)

        var isLoaded: Bool {
            if case .loaded = self { true } else { false }
        }
    }

    let content: Content
    let onSelect: (ICloudBackup) -> Void
    let onRetry: () -> Void
    let onDismiss: () -> Void
    @Environment(\.isShortScreen) private var isShort

    var body: some View {
        switch content {
        case .loading:
            loading
        case .loaded(let backups) where backups.isEmpty:
            notice(
                title: "No backups found",
                message: "We couldn't find any wallet backups in this iCloud account. Back up a wallet and it will show up here.",
                buttonTitle: "Dismiss",
                action: onDismiss
            )
        case .loaded(let backups):
            list(backups)
        case .failed(let problem):
            notice(title: "Couldn't open iCloud", message: LocalizedStringKey(problem.message), buttonTitle: "Try again", action: onRetry)
        }
    }

    // MARK: List

    private func list(_ backups: [ICloudBackup]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                StepHeading(
                    title: "Encrypted and stored in your iCloud",
                    message: "Only you can restore these wallets. Pick one to restore it on this device."
                )

                card(backups)
                    .padding(.top, StepLayout.headingGap(isShort: isShort))
            }
            .stepContent()
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        // The card is wider than the content, reaching almost to the edges of the screen.
        .scrollClipDisabled()
    }

    /// The backups in a flat card that is wider than the content, so the names line up with the heading above.
    private func card(_ backups: [ICloudBackup]) -> some View {
        VStack(spacing: UISettings.spacingMedium) {
            ForEach(Array(backups.enumerated()), id: \.element.id) { index, backup in
                if index > 0 {
                    RowDivider()
                }
                row(backup)
            }
        }
        // Black on the light card, white on the dark one, as in the transactions: the device's scheme, not the flow's colour.
        .foregroundStyle(Color.primary)
        // Its icons follow the card, not the flow's white.
        .environment(\.iconsAreDark, nil)
        .padding(UISettings.spacingLarge)
        .background { FlatBackground(shape: RoundedRectangle(cornerRadius: UISettings.cornerRadiusM)) }
        .padding(.horizontal, UISettings.spacingSmall - StepLayout.contentInset)
    }

    private func row(_ backup: ICloudBackup) -> some View {
        Button { onSelect(backup) } label: {
            HStack(spacing: UISettings.spacingMedium) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(backup.name)
                    Text(backup.dateText)
                        .foregroundStyle(Color.primary.opacity(0.5))
                }
                .appFont(.small)
                Spacer(minLength: 0)
                AppIcon("chevron_right")
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(backup.name), \(backup.dateText)")
    }

    // MARK: Loading

    private var loading: some View {
        VStack(alignment: .leading, spacing: 0) {
            StepHeading(title: "Looking in your iCloud", message: "Finding your wallet backups.")
                .stepContent()

            // Centred in the room under the heading.
            Spacer(minLength: 0)
            SuccessCheckmark(isLoading: true)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
        }
    }

    // MARK: Nothing to pick

    /// A heading, a picture and one button: for no backups, and for iCloud not answering.
    private func notice(title: LocalizedStringKey, message: LocalizedStringKey, buttonTitle: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                StepHeading(title: title, message: message)

                // Centred in the room between the heading and the button.
                Spacer(minLength: 0)
                EmptyStateImage()
                    .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            }
            .stepContent()

            PillButton(buttonTitle, style: .black, size: .large, action: action)
                .stepContent()
                .padding(.bottom, StepLayout.bottomInset(isShort: isShort))
        }
    }
}
