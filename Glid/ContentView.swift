//
//  ContentView.swift
//  Glid
//
//  Created by Lewis Webber on 25/10/2026.
//

import SwiftUI

struct ContentView: View {
    /// Whether the Get Started screen is showing over the wallet. See `DevSettings.startsOnGetStarted`. With no
    /// wallets there is nothing to show, so it starts here too.
    @State private var showsGetStarted = DevSettings.startsOnGetStarted || WalletStore.shared.wallets.isEmpty
    /// Whether the wallet screen is rounded to the device's corners: from a scanner opening until it has closed.
    @State private var isScreenMasked = false
    /// Whether the app follows the device's light or dark setting, or is always one of them. Changed in the theme
    /// switcher.
    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.system
    /// The lock in front of the wallet, and what is waiting for the PIN. See `AppLock`.
    private let lock = AppLock.shared

    var body: some View {

        // Nothing is pushed on the stack any more. It stays because the scanner's zoom and the corner mask below were
        // tuned with it: take it out only with those checked.
        NavigationStack {
            // The corners, and the black behind them, are on the wallet screen inside the stack, not around it:
            // the scanner's zoom transition scales the screen inside the stack (the stack is a UIKit navigation
            // controller), so anything outside it stays put and doesn't scale with it.
            WalletView(
                // The entrance plays when the wallet is revealed from Get Started.
                isRevealed: !showsGetStarted,
                // The profile photo is a work in progress: for now it is a shortcut to the onboarding.
                onProfile: { setGetStartedShowing(true) }
            )
                // The wallet screen is one layout in the height of the display (its overlays sit at the bottom of it): at the largest
                // accessibility sizes the top bar and the balance made it taller than the display, which pushed Receive's buttons off the bottom.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                // Rounds the screen to the device's corners, but only while a scanner is open: the zoom scales the
                // wallet back, and it needs the corners to look like a card instead of a square. At rest the screen is
                // left square, so a screen recording has no rounded edge and black around it.
                .mask {
                    if isScreenMasked {
                        ConcentricRectangle().ignoresSafeArea()
                    } else {
                        Rectangle().ignoresSafeArea()
                    }
                }
                // Black behind the rounded corners, so the light-mode background never shows as a white edge there.
                .background(Color.black.ignoresSafeArea())
                // The navigation stack's own background is opaque too, and would show there instead.
                .containerBackground(Color.black, for: .navigation)
                // The navigation modifiers live here rather than on `WalletView`: that view updates on every frame
                // of a drag, and the stack re-applies these each time, which made swipes jitter.
                // The app follows the appearance picked in the theme switcher, which is the device's light or dark
                // setting unless changed. Whichever it is, the top of the screen is dark, so the status bar (clock,
                // signal) keeps white content.
                .lightStatusBarContent()
                // The wallet screen draws its own top bar.
                .toolbar(.hidden, for: .navigationBar)
        }
        .environment(\.isScreenMasked, $isScreenMasked)
        .readsScreenSpace()
        .windowAppearance(appearance.userInterfaceStyle, fadeDuration: ThemeSwitcherTiming.appearanceFadeDuration)
        // And black behind the whole screen, which is what shows around the wallet as it zooms out.
        .windowBackground(.black)
        // The Get Started screen covers the wallet, and fades away to reveal it.
        .overlay {
            if showsGetStarted {
                OnboardingView(security: SecuritySetup.detect(), onFinish: { setGetStartedShowing(false) })
                    .transition(.opacity)
            }
        }
        // The last wallet removed: there is nothing to show but where to start again.
        .onChange(of: WalletStore.shared.wallets.isEmpty) { _, isEmpty in
            if isEmpty { setGetStartedShowing(true) }
        }
        // The PIN screen shuts the app until it is entered, and again while the app has been away for a while, and approves a payment.
        // It is a window of its own, over the screen's background, as everything else is faded out then: see `LockWindow` and
        // `PrivacyCover`.
        .onChange(of: lock.isLocked) { showLock() }
        .onChange(of: lock.authorization != nil) { showLock() }
        // Locked as the app opens: the PIN screen is up from the start, over the background.
        .onAppear {
            LockWindow.shared.update()
            // The mark for the app switcher is in a window of its own, in front of any sheet.
            AppSwitcherMarkWindow.shared.prepare()
            // The offline pill is in a window of its own too, in front of everything.
            OfflineIndicator.shared.prepare()
            // And the toast, above both.
            ToastCenter.shared.prepare()
        }
        // The screens fade their content out while the app is leaving the front and while Face ID is asked for.
        .onChange(of: lock.isAuthenticating, initial: true) { _, isAuthenticating in
            PrivacyCover.shared.setAuthenticating(isAuthenticating)
        }
    }

    private func showLock() {
        LockWindow.shared.update()
        PrivacyCover.shared.update()
    }

    private func setGetStartedShowing(_ isShowing: Bool) {
//        withAnimation(.easeInOut(duration: 0.5)) {
            showsGetStarted = isShowing
//        }
    }
}

extension EnvironmentValues {
    /// Set to true as a scanner opens and back to false once it has closed. See `ContentView`.
    @Entry var isScreenMasked: Binding<Bool> = .constant(false)
}
