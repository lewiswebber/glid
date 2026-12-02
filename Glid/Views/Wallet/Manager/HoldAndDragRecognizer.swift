//
//  HoldAndDragRecognizer.swift
//  Glid
//

import SwiftUI
import UIKit

/// Hold, then drag: a long press that goes on to follow the finger. It is a UIKit recognizer because SwiftUI's own way, a long press
/// sequenced before a drag, or a drag beside the long press, kept the list it sits over from scrolling at all, while this one fails
/// by itself as soon as the finger moves before the hold is over, and leaves the scroll to the list. Put it as the `background` of
/// the scrolling area: it listens to the touches of everything in front of it, takes none from them, and reports where the finger is
/// in the background's own coordinates, which are the scrolling area's.
struct HoldAndDragRecognizer: UIViewRepresentable {
    var isEnabled = true
    var minimumDuration: TimeInterval
    /// The hold is over, with the finger at this point.
    let onBegan: (CGPoint) -> Void
    let onMoved: (CGPoint) -> Void
    /// The finger is lifted, or the touch is taken away.
    let onEnded: () -> Void

    func makeUIView(context: Context) -> UIView {
        let view = AttachingView()
        view.isUserInteractionEnabled = false
        view.coordinator = context.coordinator
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        coordinator.recognizer?.minimumPressDuration = minimumDuration
        coordinator.recognizer?.isEnabled = isEnabled
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    /// Puts the recognizer on the top view of the tree the background is in, once it has a window, so it sees the touches of the views in front.
    final class AttachingView: UIView {
        weak var coordinator: Coordinator?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            // The top of the view tree under the window: the hit view is somewhere in it, whichever branch of SwiftUI's views it is in.
            var top: UIView? = self
            while let above = top?.superview, !(above is UIWindow) { top = above }
            coordinator?.attach(to: window == nil ? nil : top, measuring: self)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: HoldAndDragRecognizer
        private(set) var recognizer: UILongPressGestureRecognizer?
        private weak var host: UIView?
        private weak var measuring: UIView?

        init(parent: HoldAndDragRecognizer) {
            self.parent = parent
        }

        func attach(to host: UIView?, measuring: UIView) {
            if let recognizer, let old = self.host { old.removeGestureRecognizer(recognizer) }
            recognizer = nil
            self.measuring = measuring
            guard let host else { return }
            let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(handle(_:)))
            recognizer.minimumPressDuration = parent.minimumDuration
            recognizer.isEnabled = parent.isEnabled
            recognizer.cancelsTouchesInView = false
            recognizer.delegate = self
            host.addGestureRecognizer(recognizer)
            self.recognizer = recognizer
            self.host = host
        }

        @objc private func handle(_ recognizer: UILongPressGestureRecognizer) {
            guard let measuring else { return }
            let point = recognizer.location(in: measuring)
            switch recognizer.state {
            case .began: parent.onBegan(point)
            case .changed: parent.onMoved(point)
            case .ended, .cancelled, .failed: parent.onEnded()
            default: break
            }
        }

        /// Only a touch that starts inside the scrolling area.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let measuring else { return false }
            return measuring.bounds.contains(touch.location(in: measuring))
        }

        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }
}
