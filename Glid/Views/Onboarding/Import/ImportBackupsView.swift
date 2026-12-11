//
//  ImportBackupsView.swift
//  Glid
//

import SwiftUI

/// The backups found in the person's iCloud, to pick one to restore. There is one for all the wallets (what is in it can't be read before
/// its password: not even the names), and there may be older ones, one for each wallet. With only the one for all the wallets there is nothing
/// to pick, and the flow goes straight to its password (`Found.onlyChoice`); this list is for when there are older ones too. While they are
/// being looked for it says so; when they can't be (no iCloud, no connection) it says why and offers to try again; with none, it says so
/// and offers to go back.
struct ImportBackupsView: View {
    /// What was found.
    struct Found {
        var wallets: WalletsBackup?
        var older: [ICloudBackup]

        var isEmpty: Bool { wallets == nil && older.isEmpty }

        /// The backup to open without asking which, when there is only one: the one of all the wallets, with no older ones beside it.
        var onlyChoice: Choice? {
            if let wallets, older.isEmpty { .wallets(wallets) } else { nil }
        }
    }

    /// What was picked.
    enum Choice {
        case wallets(WalletsBackup)
        case older(ICloudBackup)
    }

    /// What there is to show: the wait, the backups found (maybe none), or why they couldn't be looked for.
    enum Content {
        case loading
        case loaded(Found)
        case failed(BackupStoreError)

        var isLoaded: Bool {
            if case .loaded = self { true } else { false }
        }
    }

    let content: Content
    let onSelect: (Choice) -> Void
    let onRetry: () -> Void
    let onDismiss: () -> Void
    @Environment(\.isShortScreen) private var isShort

    var body: some View {
        switch content {
        case .loading:
            loading
        case .loaded(let found) where found.isEmpty:
            notice(
                title: "No backup found",
                message: "We couldn't find a wallet backup in this iCloud account.",
                buttonTitle: "Dismiss",
                action: onDismiss
            )
        case .loaded(let found):
            list(found)
        case .failed(let problem):
            notice(title: "Couldn't open iCloud", message: LocalizedStringKey(problem.message), buttonTitle: "Try again", action: onRetry)
        }
    }

    // MARK: List

    private func list(_ found: Found) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                StepHeading(title: "Your iCloud backup", message: "Pick it, then enter its password.")

                VStack(alignment: .leading, spacing: UISettings.spacingMedium) {
                    if let wallets = found.wallets {
                        card([row(title: "Backup of all your wallets", date: wallets.date) { onSelect(.wallets(wallets)) }])
                    }
                    if !found.older.isEmpty {
                        Text("Older backups")
                            .appFont(.small)
                            .textCase(.uppercase)
                            .stepText(0.5)
                            .padding(.top, found.wallets == nil ? 0 : UISettings.spacingMedium)
                        card(found.older.map { backup in row(title: backup.name, date: backup.date) { onSelect(.older(backup)) } })
                    }
                }
                .padding(.top, StepLayout.headingGap(isShort: isShort))
            }
            .stepContent()
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        // The card is wider than the content, reaching almost to the edges of the screen.
        .scrollClipDisabled()
    }

    /// Backups in a flat card that is wider than the content, so the names line up with the heading above.
    private func card(_ rows: [some View]) -> some View {
        VStack(spacing: UISettings.spacingMedium) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                if index > 0 {
                    RowDivider()
                }
                row
            }
        }
        // Black on the light card, white on the dark one, as in the transactions: the device's scheme, not the flow's colour.
        .foregroundStyle(Color.primary)
        // Its icons follow the card, not the flow's white.
        .environment(\.iconsAreDark, nil)
        .managerCard(widerThanText: true)
    }

    private func row(title: String, date: Date, action: @escaping () -> Void) -> some View {
        let dateText = date.backupStamp
        return Button(action: action) {
            HStack(spacing: UISettings.spacingMedium) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: title)
                    Text("Backed up \(dateText)")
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
    }

    // MARK: Loading

    private var loading: some View {
        VStack(alignment: .leading, spacing: 0) {
            StepHeading(title: "Looking in your iCloud", message: "Finding your backup.")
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
