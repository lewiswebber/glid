//
//  AppSwitcherMarkWindow.swift
//  Glid
//

import SwiftUI
import UIKit

/// Holds `AppSwitcherMark` in a window of its own, above the app's. A sheet is presented above the app's own view, so a mark drawn
/// there would be behind one; a window is in front of everything. It is clear, and the mark is only visible while `PrivacyCover` says
/// so, so it costs nothing the rest of the time. It is below the PIN screen (`LockWindow`), which the mark isn't shown over anyway.
@MainActor
final class AppSwitcherMarkWindow {
    static let shared = AppSwitcherMarkWindow()

    private var window: UIWindow?

    private init() {}

    /// Makes the window, once, ready for the moment the app leaves.
    func prepare() {
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }

        let host = UIHostingController(rootView: AppSwitcherMark())
        host.view.backgroundColor = .clear
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 10
        window.backgroundColor = .clear
        window.rootViewController = host
        // Never in the way of a touch.
        window.isUserInteractionEnabled = false
        window.isHidden = false
        self.window = window
    }
}

/// The mark on the background while the app is in the app switcher: the eye with a line through it, from the design, at the size it
/// was drawn (the picture's own), centred on the screen and then moved up a little. Faint, at 30%.
struct AppSwitcherMark: View {
    private let cover = PrivacyCover.shared

    /// How strong the mark is.
    private static let opacity = 0.3

    var body: some View {
        Image("AppSwitcherHidden")
            .offset(y: -40)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Centred on the screen, not on its safe area, as the design is.
            .ignoresSafeArea()
            .opacity(cover.showsMark ? Self.opacity : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
