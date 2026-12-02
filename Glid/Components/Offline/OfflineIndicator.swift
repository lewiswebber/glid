//
//  OfflineIndicator.swift
//  Glid
//

import Observation
import SwiftUI
import UIKit

/// Shows `OfflinePill` over everything while the phone has no connection, in a window of its own, above the app's: a sheet is
/// presented above the app's own view, so a pill drawn there would be behind one. The window is clear and lets every touch through.
/// It goes a little lower while something full height (the open transactions card, the wallet manager) is up, which `WalletView`
/// says with `isLowered`.
@MainActor
@Observable
final class OfflineIndicator {
    static let shared = OfflineIndicator()

    /// True while a full-height sheet is open: what sits under the status bar goes lower, clear of the sheet's top.
    var isLowered = false

    /// How far up from the top of the safe area (under the status bar) the pill sits (it overlaps it), and how far down it goes while a
    /// full-height sheet is open. From the design (57 and 73 on a phone whose safe area starts at 62).
    private static let overlapsSafeArea: CGFloat = 5
    private static let loweredBy: CGFloat = 16

    /// Where the top of the pill is from the top of the safe area: negative above it. A toast at the top shares it, so the two line up.
    var topOffset: CGFloat {
        (isLowered ? Self.loweredBy : 0) - Self.overlapsSafeArea
    }

    @ObservationIgnored private var window: UIWindow?

    private init() {}

    /// Starts watching the connection and makes the window, once.
    func prepare() {
        NetworkMonitor.shared.start()
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }

        let host = UIHostingController(rootView: OfflinePill())
        host.view.backgroundColor = .clear
        let window = UIWindow(windowScene: scene)
        // Above the PIN screen (`LockWindow`) too: being offline matters there as well.
        window.windowLevel = .alert + 60
        window.backgroundColor = .clear
        window.rootViewController = host
        // Never in the way of a touch.
        window.isUserInteractionEnabled = false
        window.isHidden = false
        self.window = window
    }
}

/// The pill from the design: a red dot and "Offline" on black, at the top right, in the row under the status bar. When the connection
/// comes back the dot turns green and the text blurs into "Online", for a couple of seconds, then the pill goes.
struct OfflinePill: View {
    private let monitor = NetworkMonitor.shared
    private let indicator = OfflineIndicator.shared

    var body: some View {
        // Laid out inside the safe area, so the pill starts under the status bar, wherever that ends on this phone.
        pill
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .padding(.trailing, UISettings.spacingXL)
            .offset(y: indicator.topOffset)
            .opacity(monitor.isOffline || monitor.showsBackOnline ? 1 : 0)
            .animation(.smooth(duration: 0.3), value: monitor.isOffline || monitor.showsBackOnline)
            .animation(.smooth, value: monitor.isOffline)
            .animation(.smooth(duration: 0.4), value: indicator.isLowered)
            .allowsHitTesting(false)
    }

    private var pill: some View {
        HStack(spacing: UISettings.spacingSmall) {
            Circle()
                .fill(monitor.isOffline ? UISettings.errorColor : UISettings.successColor)
                .frame(width: UISettings.sizeXS, height: UISettings.sizeXS)
            // A changed text blurs into the new one, as the Copy button's does.
            Text(monitor.isOffline ? "Offline" : "Online")
                .appFont(.tiny)
                .foregroundStyle(.white.opacity(0.5))
                .id(monitor.isOffline)
                .transition(.blurReplace)
        }
        .padding(.horizontal, UISettings.spacingSmall)
        .frame(height: UISettings.sizeSmall)
        .background(.black.opacity(UISettings.blackOpacity), in: Capsule())
        .accessibilityElement(children: .combine)
    }
}
