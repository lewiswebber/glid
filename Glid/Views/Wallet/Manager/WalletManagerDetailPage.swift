//
//  WalletManagerDetailPage.swift
//  Glid
//

import SwiftUI

/// The second page of the wallet manager: one wallet's name, with a button to rename it in place, and the settings of the
/// wallet: its address to copy, its theme (which opens the theme switcher), the iCloud backup and the recovery phrase, which
/// are pages of their own.
struct WalletManagerDetailPage: View {
    let wallet: Wallet
    let bottomInset: CGFloat
    /// The space above the header.
    let topInset: CGFloat
    /// Called when Theme is tapped: the theme switcher opens on this wallet.
    let onChangeTheme: () -> Void
    let onICloudBackup: () -> Void
    let onShowSecretPhrase: () -> Void
    /// Called when Remove wallet is tapped: the manager asks first.
    let onRemove: () -> Void
    let onBack: () -> Void

    /// Whether the name is being edited in place, and what has been typed so far.
    @State private var isRenaming = false
    @State private var draftName = ""
    @FocusState private var nameIsFocused: Bool
    @Environment(\.isShortScreen) private var isShort
    /// Whether the address was just copied, which the row says for a moment, and the count of copies for the haptic.
    @State private var didCopyAddress = false
    @State private var copyCount = 0
    @State private var copyTask: Task<Void, Never>?
    /// How long the row says it has copied.
    private let copiedDuration = 1.5

    private let destructiveColor = WalletManagerLayout.destructiveColor
    /// The settings card, and the button under it, are as wide as the sheet less this at each side: wider than the content
    /// above them.
    private let cardInset = WalletManagerLayout.cardInset

    var body: some View {
        VStack(spacing: 0) {
            WalletManagerPageHeader(title: "Manage wallet", onBack: onBack)
                .stepContent()

            Spacer(minLength: UISettings.spacingXL)

            nameBlock
                .padding(.horizontal, WalletManagerLayout.inset)
                // Sits above the middle of the room it has, as the design has it.
                .padding(.bottom, isShort ? UISettings.spacingXL : UISettings.spacingXL * 2)
                .stepContent()

            Spacer(minLength: UISettings.spacingXL)

            VStack(spacing: UISettings.spacingSmall) {
                settings
                removeButton
            }
            .padding(.horizontal, cardInset)
            .stepContent()
        }
        .padding(.top, topInset)
        .padding(.bottom, bottomInset + (isShort ? UISettings.spacingLarge : UISettings.spacingSmall))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .sensoryFeedback(.success, trigger: copyCount)
    }

    // MARK: Name

    /// The name, which is edited where it is: Rename turns it into a field, and the button into Done.
    private var nameBlock: some View {
        VStack(spacing: UISettings.spacingMedium) {
            TextField("Wallet Name", text: $draftName)
                .focused($nameIsFocused)
                .submitLabel(.done)
                .onSubmit(finishRenaming)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                // Not editing, it reads as the wallet's name: the field is only there to be typed in.
                .allowsHitTesting(isRenaming)
                // A tap on the name starts renaming it too, as the button does.
                .overlay {
                    if !isRenaming {
                        Color.clear
                            .contentShape(.rect)
                            .onTapGesture(perform: startRenaming)
                            .accessibilityHidden(true)
                    }
                }
                .appFont(.amount, weight: .light)
                .tracking(UISettings.fontAmount * -0.06)
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .onAppear { draftName = wallet.name }
                // The same limit as when the wallet was named.
                .onChange(of: draftName) {
                    if draftName.count > Wallet.maxNameLength { draftName = String(draftName.prefix(Wallet.maxNameLength)) }
                }
                .onChange(of: wallet.name) { _, name in
                    if !isRenaming { draftName = name }
                }

            Button(action: isRenaming ? finishRenaming : startRenaming) {
                ZStack {
                    Text(isRenaming ? "Done" : "Rename")
                        .id(isRenaming)
                        .transition(.blurReplace)
                }
                .appFont(.small)
                .textCase(.uppercase)
                .padding(.horizontal, UISettings.spacingLarge)
                .padding(.vertical, UISettings.spacingMedium)
                .background { FlatBackground(shape: Capsule()) }
                .contentShape(Capsule())
                .animation(.smooth(duration: 0.3), value: isRenaming)
            }
            .buttonStyle(.plain)
        }
    }

    private func startRenaming() {
        draftName = wallet.name
        isRenaming = true
        nameIsFocused = true
    }

    /// Keeps the name that was typed, unless it is empty.
    private func finishRenaming() {
        let name = String(draftName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Wallet.maxNameLength))
        if !name.isEmpty, name != wallet.name {
            wallet.name = name
            WalletStore.shared.saveName(of: wallet)
        }
        draftName = wallet.name
        isRenaming = false
        nameIsFocused = false
    }

    // MARK: Settings

    private var settings: some View {
        VStack(spacing: UISettings.spacingMedium) {
            WalletManagerRow("Theme", "\(wallet.variant.name) \(wallet.theme.name)", action: onChangeTheme) {
                ThemeThumbnail(theme: wallet.theme, variant: wallet.variant)
                    .frame(width: WalletManagerLayout.circleSize, height: WalletManagerLayout.circleSize)
                    .accessibilityHidden(true)
            }
            RowDivider()
            WalletManagerRow(
                "Your address",
                didCopyAddress ? "Copied" : wallet.address.abbreviated(prefix: 4, suffix: 4),
                accessory: .copy,
                action: copyAddress
            )
            RowDivider()
            // Only says whether the wallet is in the iCloud backup; one that isn't opens the backup page, to turn it on.
            WalletManagerRow("iCloud backup", wallet.backupSummary, accessory: wallet.backupDate == nil ? .chevron : .none) {
                if wallet.backupDate == nil { onICloudBackup() }
            }
            RowDivider()
            WalletManagerRow("Show recovery phrase", AppLock.shared.approvalRequirement, action: onShowSecretPhrase)
        }
        .managerCard(verticalPadding: UISettings.spacingXL)
    }

    /// Copies the address, and says so for a moment. Copying again starts the wait over.
    private func copyAddress() {
        UIPasteboard.general.string = wallet.address
        copyCount += 1
        copyTask?.cancel()
        withAnimation(.smooth(duration: 0.2)) { didCopyAddress = true }
        copyTask = Task {
            try? await Task.sleep(for: .seconds(copiedDuration))
            guard !Task.isCancelled else { return }
            withAnimation(.smooth(duration: 0.2)) { didCopyAddress = false }
        }
    }

    private var removeButton: some View {
        Button(action: onRemove) {
            Text("Remove wallet")
                .appFont(.small)
                .textCase(.uppercase)
                .foregroundStyle(destructiveColor)
                .frame(maxWidth: .infinity)
                .frame(height: UISettings.sizeLarge)
                .background { FlatBackground(shape: Capsule()) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
