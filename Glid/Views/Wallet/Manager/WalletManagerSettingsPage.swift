//
//  WalletManagerSettingsPage.swift
//  Glid
//

import SwiftUI

/// The settings page of the wallet manager: its title in the middle of the header, then three cards of rows. The first: the contacts and the display currency, which is chosen once and rarely changed. The second: the PIN, Face ID or Touch ID on or off, and
/// how long the app can be away before it asks for the PIN again. The third: a way in to the wallets whose keys this phone holds. All belong to the
/// app, not to a wallet. With the mock, Log out at the bottom goes back to Get Started, to design it with.
struct WalletManagerSettingsPage: View {
    let bottomInset: CGFloat
    /// The space above the header.
    let topInset: CGFloat
    /// Called when Change PIN is tapped: the manager asks for the old one before it goes on.
    let onChangePIN: () -> Void
    /// Called when the wallets kept on this iPhone are tapped.
    let onManageKeptWallets: () -> Void
    /// Called when Contacts is tapped.
    let onOpenContacts: () -> Void
    /// Called when the display currency is tapped.
    let onOpenCurrency: () -> Void
    /// Called when Log out is tapped (the mock only): the screen goes back to Get Started.
    let onLogOut: () -> Void
    /// Set while the cards are scrolled away from their top, so a swipe down scrolls them instead of closing the sheet.
    @Binding var blocksSwipeDown: Bool
    let onBack: () -> Void

    /// Where Log out is, with the mock: fixed at the bottom while the cards fit above it, and under the last card, scrolling with them, when they
    /// don't (a short screen). Worked out from the heights of the cards, of the room they scroll in, and of the button, which is kept from when it
    /// was first laid out at the bottom.
    @State private var logOutIsInline = false
    @State private var cardsHeight: CGFloat = 0
    @State private var viewportHeight: CGFloat = 0
    @State private var logOutHeight: CGFloat = 0

    private let lock = AppLock.shared
    @AppStorage(Currency.storageKey) private var currencyCode = Currency.defaultCode

    /// The phone has Face ID or Touch ID ready. The mock shows the setting either way, so it can be designed.
    private var offersBiometrics: Bool {
        lock.canOfferBiometrics || !AppLock.isEnforced
    }

    var body: some View {
        VStack(spacing: 0) {
            WalletManagerPageHeader(title: "Settings", onBack: onBack)
                .padding(.bottom, WalletManagerLayout.headerGap)
                .stepContent()

            // Three cards: what is about the person (contacts, the display currency), the app's security, and what the phone keeps. They scroll
            // when the screen is too short for all three.
            ScrollView {
                VStack(spacing: 0) {
                    VStack(spacing: UISettings.spacingMedium) {
                        card {
                            contactsRow
                            RowDivider()
                            currencyRow
                        }

                        card {
                            WalletManagerRow("Change PIN", "Choose a new PIN", action: onChangePIN) {
                                WalletManagerSymbol(systemName: "lock")
                            }
                            if offersBiometrics {
                                RowDivider()
                                biometricsRow
                            }
                            RowDivider()
                            lockDelayRow
                        }

                        // The wallets the Keychain holds: the link is shown or not by `DevSettings.showsKeychainWalletsInSettings`.
                        if DevSettings.showsKeychainWalletsInSettings {
                            card {
                                WalletManagerRow("Wallets on this phone", "Manage wallets whose keys are kept on this phone", action: onManageKeptWallets) {
                                    WalletManagerSymbol(systemName: "list.bullet")
                                }
                                .wrapsText()
                            }
                        }
                    }
                    .padding(.horizontal, WalletManagerLayout.cardInset)
                    .padding(.top, UISettings.spacingXL - WalletManagerLayout.headerGap)
                    .padding(.bottom, UISettings.spacingXL)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardsHeight = $0; updateLogOutPlace() }

                    if logOutIsInline { logOutButton.padding(.bottom, UISettings.spacingXL) }
                }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .fadesAtScrollEdges()
            .blocksSwipeDownWhenScrolled($blocksSwipeDown)
            .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height } action: { _, height in
                viewportHeight = height
                updateLogOutPlace()
            }
            .stepContent()

            if !logOutIsInline { logOutButton }
        }
        .padding(.top, topInset)
        .padding(.bottom, bottomInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onDisappear { blocksSwipeDown = false }
    }

    /// Log out is only a way to the Get Started screen, to design it with the mock. Real wallets have none.
    @ViewBuilder
    private var logOutButton: some View {
        if DevSettings.dataSource == .mock {
            TextButton("Log out", size: .small, action: onLogOut)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if !logOutIsInline, $0 > 0 { logOutHeight = $0 } }
                .stepContent()
        }
    }

    /// Puts Log out under the cards when they wouldn't fit above it. The room the cards have with it at the bottom is what they scroll in now,
    /// less the button's height while it is inline.
    private func updateLogOutPlace() {
        guard DevSettings.dataSource == .mock, cardsHeight > 0, viewportHeight > 0, logOutHeight > 0 else { return }
        let roomWithButtonAtBottom = viewportHeight - (logOutIsInline ? logOutHeight : 0)
        let isInline = cardsHeight > roomWithButtonAtBottom
        if isInline != logOutIsInline { logOutIsInline = isInline }
    }

    /// A group of rows in a rounded card.
    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: UISettings.spacingMedium) {
            content()
        }
        .managerCard()
    }

    /// The contacts, saved names for addresses.
    private var contactsRow: some View {
        WalletManagerRow("Contacts", "Manage your contacts", action: onOpenContacts) {
            WalletManagerSymbol(systemName: "person.crop.circle")
        }
    }

    /// The display currency: its flag and name, opening the list of currencies.
    private var currencyRow: some View {
        let currency = Currency.named(currencyCode)
        return WalletManagerRow("Display currency", currency.name, action: onOpenCurrency) {
            CurrencyFlag(currency: currency)
                .frame(width: WalletManagerLayout.circleSize, height: WalletManagerLayout.circleSize)
        }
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
