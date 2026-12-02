//
//  WalletManagerSecurityPage.swift
//  Glid
//

import SwiftUI

/// The security settings page of the wallet manager, laid out like the display currency's: its title in the middle of the header.
/// A way to change the PIN, Face ID or Touch ID on or off, and how long the app can be away before it asks for the PIN again. All
/// belong to the app, not to a wallet. Under their own heading ("Manage backups"), two ways in to what is kept outside the app's own
/// settings: the iCloud backups and the wallets whose keys this phone holds.
struct WalletManagerSecurityPage: View {
    let bottomInset: CGFloat
    /// The space above the header.
    let topInset: CGFloat
    /// Called when Change PIN is tapped: the manager asks for the old one before it goes on.
    let onChangePIN: () -> Void
    /// Called when Manage iCloud backups, or the wallets kept on this iPhone, is tapped.
    let onManageBackups: () -> Void
    let onManageKeptWallets: () -> Void
    let onBack: () -> Void

    private let lock = AppLock.shared

    /// The phone has Face ID or Touch ID ready. The mock shows the setting either way, so it can be designed.
    private var offersBiometrics: Bool {
        lock.canOfferBiometrics || !AppLock.isEnforced
    }

    var body: some View {
        VStack(spacing: 0) {
            WalletManagerPageHeader(title: "Security settings", onBack: onBack)
                .stepContent()

            VStack(alignment: .leading, spacing: UISettings.spacingMedium) {
                WalletManagerRow("Change PIN", "Choose a new PIN", action: onChangePIN) {
                    WalletManagerSymbol(systemName: "lock")
                }
                if offersBiometrics {
                    RowDivider()
                    biometricsRow
                }
                RowDivider()
                lockDelayRow

                // What is kept outside the app's own settings above, under a heading of its own.
                Text("Manage backups")
                    .appFont(.small)
                    .textCase(.uppercase)
                    .foregroundStyle(.primary.opacity(0.5))
                    .padding(.top, UISettings.spacingXL - UISettings.spacingMedium)
                    .padding(.bottom, UISettings.spacingSmall)

                WalletManagerRow("Manage iCloud backups", "Remove backups from your iCloud", action: onManageBackups) {
                    WalletManagerSymbol(systemName: "icloud")
                }
                .wrapsText()
                RowDivider()
                WalletManagerRow("Wallets on this Phone", "Remove wallets whose keys are kept on this phone", action: onManageKeptWallets) {
                    WalletManagerSymbol(systemName: "key")
                }
                .wrapsText()
            }
            .padding(.horizontal, WalletManagerLayout.inset)
            .padding(.top, UISettings.spacingXL)
            .stepContent()

            Spacer(minLength: 0)
        }
        .padding(.top, topInset)
        .padding(.bottom, bottomInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// Face ID or Touch ID, with the system's own switch at the end of the row, where a row's arrow is.
    private var biometricsRow: some View {
        HStack(spacing: UISettings.spacingMedium) {
            WalletManagerSymbol(systemName: lock.usesTouchID ? "touchid" : "faceid")

            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: lock.biometricName)
                Text(lock.usesTouchID ? "Open Glid and approve sends with a touch" : "Open Glid and approve sends with a glance")
                    .foregroundStyle(.primary.opacity(0.5))
            }
            .appFont(.small)

            Spacer(minLength: UISettings.spacingMedium)

            Toggle(isOn: Binding(get: { lock.biometricsEnabled }, set: setBiometrics)) {
                Text(verbatim: lock.biometricName)
            }
            .labelsHidden()
        }
    }

    /// How long the app can be away before it asks for the PIN again. The row says what it is; the button at its end shows the
    /// choice and opens the system's menu of the others, with a tick at the current one. Changing it asks for nothing.
    private var lockDelayRow: some View {
        HStack(spacing: UISettings.spacingMedium) {
            WalletManagerSymbol(systemName: "lock.open")

            VStack(alignment: .leading, spacing: 0) {
                Text("App Lock")
                // Two lines at the usual size; at the largest text sizes it takes the lines it needs.
                Text("How soon the app locks once closed")
                    .foregroundStyle(.primary.opacity(0.5))
            }
            .appFont(.small)
            .multilineTextAlignment(.leading)

            Spacer(minLength: UISettings.spacingMedium)

            Menu {
                Picker("App Lock", selection: Binding(get: { lock.lockDelay }, set: lock.setLockDelay)) {
                    ForEach(LockDelay.allCases) { delay in
                        Text(delay.title).tag(delay)
                    }
                }
            } label: {
                HStack(spacing: UISettings.spacingXS) {
                    Text(lock.lockDelay.shortTitle)
                        .appFont(.small)
                        .lineLimit(1)
                    AppIcon("chevron_down").accessibilityHidden(true)
                }
                .foregroundStyle(.primary)
                .padding(.leading, UISettings.spacingMedium)
                .padding(.trailing, UISettings.spacingSmall)
                .padding(.vertical, UISettings.spacingSmall)
                .background { FlatBackground(shape: Capsule()) }
                .contentShape(Capsule())
            }
            .tint(.primary)
            .fixedSize()
        }
    }

    /// Turning it on asks the phone once, to show it works: if it doesn't, the switch stays off.
    private func setBiometrics(_ isOn: Bool) {
        guard isOn else {
            lock.disableBiometrics()
            return
        }
        Task {
            if !(await lock.enableBiometrics()) {
                ToastCenter.shared.show("Couldn't turn on \(lock.biometricName).", kind: .warning)
            }
        }
    }
}
