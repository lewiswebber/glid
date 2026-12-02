//
//  LockWindow.swift
//  Glid
//

import SwiftUI
import UIKit

/// Puts the PIN screen (`LockView`) in front of the app when the app is locked, and when a payment is waiting to be approved, and
/// takes it away again. It is a window of its own, above the app's, with nothing behind the PIN: the app's content is faded out
/// meanwhile (`PrivacyCover`), so the PIN is over the screen's own background, whichever screen the person is on. The onboarding's
/// own PIN steps are another thing, on the onboarding's gradient. It follows the app's light or dark setting, like the rest of the
/// app, so its keypad does.
///
/// The window is there at once, so the keypad's keys scale in where they can be seen.
@MainActor
final class LockWindow {
    static let shared = LockWindow()

    private let fade: TimeInterval = 0.25

    private var window: UIWindow?
    private var shownMode: LockView.Mode?

    private init() {}

    /// Shows, changes or removes the PIN screen, whichever the lock's state now calls for.
    func update() {
        let lock = AppLock.shared
        let wanted: LockView.Mode? = lock.isLocked ? .unlock : lock.authorization.map { .approve(reason: $0.reason) }
        guard wanted != shownMode else { return }
        if let wanted {
            present(wanted)
        } else {
            dismiss()
        }
    }

    private func present(_ mode: LockView.Mode) {
        // Already up, for another reason: the PIN screen is replaced.
        if let host = window?.rootViewController as? UIHostingController<AnyView> {
            host.rootView = content(for: mode)
            shownMode = mode
            return
        }
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }

        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 50
        // The light or dark the app has been set to (the system's, unless picked in the theme switcher).
        let appearance = AppAppearance(rawValue: UserDefaults.standard.string(forKey: AppAppearance.storageKey) ?? "") ?? .system
        window.overrideUserInterfaceStyle = appearance.userInterfaceStyle
        window.backgroundColor = .clear

        let host = UIHostingController(rootView: content(for: mode))
        host.view.backgroundColor = .clear
        window.rootViewController = host
        window.isHidden = false
        self.window = window
        shownMode = mode
    }

    private func dismiss() {
        guard let window else { return }
        shownMode = nil
        self.window = nil
        UIView.animate(withDuration: fade, delay: 0, options: [.curveEaseInOut]) {
            window.alpha = 0
        } completion: { _ in
            window.isHidden = true
        }
    }

    private func content(for mode: LockView.Mode) -> AnyView {
        // This window is outside the app's own view, so what that sets for its screens is set again here.
        AnyView(LockView(mode: mode).readsScreenSpace())
    }
}
