//
//  ToastCenter.swift
//  Glid
//

import Observation
import SwiftUI
import UIKit

/// What a toast is about, which sets the colour of its dot and the haptic that goes with it.
enum ToastKind {
    /// Something failed.
    case error
    /// Something can't be done right now, or needs attention.
    case warning
    /// Something went through.
    case success

    var color: Color {
        switch self {
        case .error: UISettings.errorColor
        case .warning: UISettings.warningColor
        case .success: UISettings.successColor
        }
    }

    fileprivate var feedback: UINotificationFeedbackGenerator.FeedbackType {
        switch self {
        case .error: .error
        case .warning: .warning
        case .success: .success
        }
    }
}

/// Where on the screen a toast sits, and so which edge it comes in from, goes back to, and can be swiped to.
enum ToastPosition {
    case top
    case bottom
}

/// A message shown on the toast.
struct Toast: Identifiable, Equatable {
    let id = UUID()
    let message: String
    let kind: ToastKind
    let position: ToastPosition
}

/// The one place any screen shows a message: errors, warnings and successes that aren't part of a screen's own layout (a field's
/// own hint stays inline). One toast shows at a time, a new one replacing the one before. It is drawn by `ToastHost`, in a window of
/// its own above everything, so it is in front of sheets and the scanner.
///
///     ToastCenter.shared.show("Couldn't reach the network. Check your connection and try again.")
///     ToastCenter.shared.show("You're offline.", kind: .warning, position: .bottom)
@MainActor
@Observable
final class ToastCenter {
    static let shared = ToastCenter()

    /// The toast on show, or nil.
    private(set) var current: Toast?

    /// How long a toast stays when it isn't told otherwise.
    nonisolated static let defaultDuration: TimeInterval = 4

    /// How it comes in and goes away.
    static let animation = Animation.spring(duration: 0.45, bounce: 0.25)

    /// Where the toast is on the screen, which `ToastWindow` lets touches through everywhere else of.
    @ObservationIgnored var toastFrame = CGRect.zero
    @ObservationIgnored private var dismissTask: Task<Void, Never>?
    @ObservationIgnored private var window: UIWindow?

    private init() {}

    /// Shows `message` and takes it away after `duration` seconds, unless it is closed or swiped away first. The same message again, while it is still up, only starts the wait
    /// over: a scanner that keeps reading the same code doesn't make it flicker.
    func show(
        _ message: String,
        kind: ToastKind = .error,
        position: ToastPosition = .top,
        duration: TimeInterval = ToastCenter.defaultDuration
    ) {
        if let current, current.message == message, current.kind == kind, current.position == position {
            scheduleDismiss(of: current.id, after: duration)
            return
        }
        let toast = Toast(message: message, kind: kind, position: position)
        UINotificationFeedbackGenerator().notificationOccurred(kind.feedback)
        UIAccessibility.post(notification: .announcement, argument: message)
        withAnimation(Self.animation) { current = toast }
        scheduleDismiss(of: toast.id, after: duration)
    }

    /// Takes the toast away, toward the edge it came from.
    func dismiss() {
        dismissTask?.cancel()
        guard current != nil else { return }
        withAnimation(Self.animation) { current = nil }
    }

    private func scheduleDismiss(of id: Toast.ID, after duration: TimeInterval) {
        dismissTask?.cancel()
        dismissTask = Task {
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled, current?.id == id else { return }
            dismiss()
        }
    }

    /// Makes the window, once.
    func prepare() {
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }

        let host = UIHostingController(rootView: ToastHost())
        host.view.backgroundColor = .clear
        let window = ToastWindow(windowScene: scene)
        // Above the offline pill and the PIN screen.
        window.windowLevel = .alert + 70
        window.backgroundColor = .clear
        window.rootViewController = host
        window.isHidden = false
        self.window = window
    }
}

/// A window that only takes the touches that land on the toast: the rest go to the app below. The toast is SwiftUI inside one
/// view, which answers for the whole window, so the touch is told apart by where the toast is.
private final class ToastWindow: UIWindow {
    /// A little room around the toast, as a finger isn't exact.
    private let touchMargin: CGFloat = 8

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let center = ToastCenter.shared
        guard center.current != nil, center.toastFrame.insetBy(dx: -touchMargin, dy: -touchMargin).contains(point) else { return nil }
        return super.hitTest(point, with: event)
    }
}
