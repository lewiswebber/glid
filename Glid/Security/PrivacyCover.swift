//
//  PrivacyCover.swift
//  Glid
//

import SwiftUI
import UIKit

/// Hides what is on screen: while the app isn't the one in front (the app switcher, a call, the control centre), while the phone is asked
/// for Face ID or Touch ID, and while the app is locked or a payment waits for the PIN. So the picture the system takes for the app
/// switcher shows nothing of the balance, the screen doesn't change as the phone's prompt comes up, and the PIN screen is over nothing
/// but the background.
///
/// It doesn't draw anything: it says whether the content should be hidden, and the screens fade their own content out and in (see
/// `fadesForPrivacy`) until all that is left is the screen's background: the wallet's theme, the onboarding's gradient, the theme
/// switcher's. A fade over the app, a blurred picture of it, a blur of the whole view and a system blur were all tried first; see the
/// notes on the lock in `CLAUDE.md` for why none did.
///
/// While the app is in the app switcher (and not locked, and not being asked for Face ID) a mark is shown on the background
/// (`showsMark`: the eye with a line through it, drawn by `AppSwitcherMark` in a window of its own, above any sheet), to say that the
/// app is hiding what is in it. It is meant for the system's picture of the app and nothing else: once that has been taken the mark is
/// taken away (`markLifetimeInBackground`), and when the app is brought back to the front it is gone at once, so opening the app from
/// the home screen never shows it.
///
/// The Face ID prompt makes the app inactive until its animation has finished, but the phone's answer comes before that: so the
/// inactivity the prompt causes is its own (`isInactiveForPrompt`), and the content comes back with the answer, not with the end of
/// the animation.
///
/// The PIN keypad needs the screen to itself: when it comes up, the keyboard is put down and the sheets and covers that are open are
/// closed (`prepareForPIN`). Nothing else does either: leaving the app, or Face ID, leaves them as they were.
///
/// The fade out takes `fadeOut` seconds and the fade in `fadeIn`, shorter, as nobody waits for what is going away but everybody for
/// what is coming back. The system takes its picture for the app switcher once the app is in the background, and a fade can be
/// caught half way, so then the content is made fully hidden at once (`isForced`, on top of the fade).
@MainActor
@Observable
final class PrivacyCover {
    static let shared = PrivacyCover()

    /// How long the content takes to fade out, and to come back.
    static let fadeOut: TimeInterval = 0.2
    static let fadeIn: TimeInterval = 0.12

    /// Whether the content is faded out. Changed inside an animation.
    private(set) var isFaded: Bool
    /// Whether the content is hidden outright, with no fade: the app is in the background, and the system's picture is being taken.
    private(set) var isForced = false
    /// Whether the content is hidden now, by the fade or outright.
    var isHidden: Bool { isFaded || isForced }
    /// Whether the app switcher's mark is showing.
    private(set) var showsMark = false
    /// Goes up each time the sheets and covers should close. What presents one watches it and closes it (see `closesForPrivacy`).
    private(set) var sheetCloseCount = 0

    /// The app isn't the one in front, as the system says.
    @ObservationIgnored private var isInactive = false
    /// The phone is being asked for Face ID or Touch ID (`AppLock.isAuthenticating`).
    @ObservationIgnored private var isAuthenticating = false
    /// The app became inactive because of the Face ID prompt, which is no reason to keep the content hidden once the phone has answered.
    @ObservationIgnored private var isInactiveForPrompt = false
    /// Looks at the app's own state while the content is hidden, so it doesn't depend on the system's word alone.
    @ObservationIgnored private var watching: Task<Void, Never>?
    /// Takes the mark away some time after the app went to the background.
    @ObservationIgnored private var markRemoval: Task<Void, Never>?

    /// How long the mark stays after the app goes to the background: long enough for the system to take its picture, which it does as
    /// soon as the app has let go, and then it is gone, so the app that is kept in memory doesn't have it when it comes back.
    private static let markLifetimeInBackground: TimeInterval = 1

    private init() {
        // Locked as the app opens: nothing is shown first, to be hidden after.
        isFaded = AppLock.shared.isLocked
        let center = NotificationCenter.default
        // Told by the system itself, and at once: the picture for the app switcher is taken as the app leaves the front.
        center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { PrivacyCover.shared.appResigned() }
        }
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { PrivacyCover.shared.appBecameActive() }
        }
        // Now the system takes its picture: whatever the fade has reached, the content is gone.
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { PrivacyCover.shared.appEnteredBackground() }
        }
        // The app is on its way back, from the icon or the switcher: the mark is gone before anything of the app is seen.
        center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { PrivacyCover.shared.appWillEnterForeground() }
        }
    }

    /// Whether the phone is being asked for Face ID or Touch ID (`AppLock.isAuthenticating`).
    func setAuthenticating(_ isAuthenticating: Bool) {
        self.isAuthenticating = isAuthenticating
        update()
    }

    /// Looks again at whether the content should be hidden: called when the app is locked or unlocked, or a payment starts or stops
    /// waiting for the PIN.
    func update() {
        let lock = AppLock.shared
        let isLockedOrAsking = lock.isLocked || lock.authorization != nil
        // Inactive for the prompt's sake counts only while the prompt is up.
        let isAway = isInactive && !isInactiveForPrompt
        let shouldFade = isAway || isAuthenticating || isLockedOrAsking
        // The mark is only for the app switcher: not over the PIN screen, and not while the phone is asked for Face ID.
        let shouldMark = isAway && !isAuthenticating && !isLockedOrAsking
        if shouldFade != isFaded {
            withAnimation(.easeOut(duration: shouldFade ? Self.fadeOut : Self.fadeIn)) { isFaded = shouldFade }
        }
        if shouldMark != showsMark {
            withAnimation(.easeOut(duration: shouldMark ? Self.fadeOut : Self.fadeIn)) { showsMark = shouldMark }
        }
    }

    /// Sets the mark with no fade.
    private func setMarkAtOnce(_ shows: Bool) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { showsMark = shows }
    }

    /// The PIN keypad has come up: the keyboard goes down, as it would be over the keypad, and the sheets and covers are closed, as
    /// they would be in the way, at once and not slid away. Whatever presents one closes it when the count changes (see
    /// `closesForPrivacy`); the share sheet, which is UIKit's own, is dismissed here.
    func prepareForPIN() {
        UIApplication.shared.dismissKeyboard()

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { sheetCloseCount += 1 }

        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows {
                var presenter = window.rootViewController
                while let presented = presenter?.presentedViewController {
                    if presented is UIActivityViewController {
                        presented.dismiss(animated: false)
                        break
                    }
                    presenter = presented
                }
            }
        }
    }

    // MARK: - The app leaving and coming back

    private func appResigned() {
        isInactive = true
        // Going inactive as the phone is being asked for Face ID is the prompt coming up, not the app leaving.
        isInactiveForPrompt = isAuthenticating
        update()
        watchForActive()
    }

    private func appEnteredBackground() {
        AppLock.shared.appEnteredBackground()
        setForced(true)
        // The mark is in the system's picture too, so it is there at once, whatever the fade has reached.
        let lock = AppLock.shared
        if !isAuthenticating && !lock.isLocked && lock.authorization == nil {
            setMarkAtOnce(true)
            removeMarkSoon()
        }
    }

    /// Takes the mark away once the system has had time to take its picture. The app is about to be suspended, so it asks the system
    /// for the few seconds it needs.
    private func removeMarkSoon() {
        markRemoval?.cancel()
        final class Assertion { var identifier = UIBackgroundTaskIdentifier.invalid }
        let assertion = Assertion()
        assertion.identifier = UIApplication.shared.beginBackgroundTask(withName: "Take the app switcher mark away") {
            UIApplication.shared.endBackgroundTask(assertion.identifier)
        }
        markRemoval = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.markLifetimeInBackground))
            if !Task.isCancelled { self?.setMarkAtOnce(false) }
            UIApplication.shared.endBackgroundTask(assertion.identifier)
        }
    }

    private func appWillEnterForeground() {
        markRemoval?.cancel()
        setMarkAtOnce(false)
    }

    private func appBecameActive() {
        // The lock first: if the app was away long enough it is locked now, so the content stays hidden instead of fading back in.
        AppLock.shared.appBecameActive()
        isInactive = false
        isInactiveForPrompt = false
        setForced(false)
        update()
    }

    /// Looks at the app's own state every moment while the content is hidden. The system says the app is active again with a message,
    /// which can come well after Control Center has gone, and kept the content hidden for a second or two.
    private func watchForActive() {
        watching?.cancel()
        watching = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(25))
                guard let self, !Task.isCancelled else { return }
                if self.isInactive, UIApplication.shared.applicationState == .active {
                    self.appBecameActive()
                    return
                }
            }
        }
    }

    private func setForced(_ isForced: Bool) {
        // No fade: it is for the moment the system takes its picture, and for the moment the content is shown again, where the fade
        // back in carries on from nothing.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { self.isForced = isForced }
    }
}

extension View {
    /// Closes what this presents (a sheet, a cover) when the PIN keypad comes up: `isPresented` is set to false, with no animation.
    /// See `PrivacyCover`.
    func closesForPrivacy(_ isPresented: Binding<Bool>) -> some View {
        onChange(of: PrivacyCover.shared.sheetCloseCount) { isPresented.wrappedValue = false }
    }

    /// Fades this out while the app is hidden for privacy (see `PrivacyCover`). Put on all of a screen but its background, which stays.
    ///
    /// With `staysOverLock` it isn't faded for the lock itself, only when the app is going away (`isForced`): for what is meant to be
    /// seen while the PIN is asked for, like the sheet about a forgotten PIN.
    func fadesForPrivacy(staysOverLock: Bool = false) -> some View {
        modifier(PrivacyFade(staysOverLock: staysOverLock))
    }
}

private struct PrivacyFade: ViewModifier {
    let staysOverLock: Bool
    private let cover = PrivacyCover.shared

    func body(content: Content) -> some View {
        content
            .opacity(cover.isFaded && !staysOverLock ? 0 : 1)
            .opacity(cover.isForced ? 0 : 1)
    }
}
