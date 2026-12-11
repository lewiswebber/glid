//
//  RevealOverlay.swift
//  Glid
//
//  Created by Lewis Webber on 28/10/2026.
//

import SwiftUI

/// How an overlay's items appear and disappear. `RevealOverlay` hands one to its content, and each item
/// uses it with `.reveal(_:index:)`.
struct OverlayReveal {
    /// What an item does besides fading and scaling in, which every style does. Chosen with the overlay's `revealStyle`.
    enum Style {
        /// Slides up from below its place, like the receive screen's items.
        case rise
        /// Comes out of a blur, like the screens of the wallet creation flow.
        case blur
    }

    let isOpen: Bool
    var style = Style.rise
    /// How far below its place each item starts, and rises from, in the `rise` style.
    var distance: CGFloat = 200
    /// How blurred each item starts, and clears from, in the `blur` style.
    var blurRadius = StepTiming.contentBlur
    /// How long each item takes to come in.
    var duration = 0.4
    /// How much each item overshoots its place before settling: 0 is no bounce, higher is bouncier.
    var bounce = 0.2
    /// How long each item waits after the one before it.
    var stagger = 0.02
    /// How long the items take to fade out when closing. They all go at once.
    var hideDuration = 0.2

    /// The animation for the item at `index`: staggered when opening, all at once when closing.
    func animation(index: Int) -> Animation {
        isOpen
//            ? .spring(duration: duration, bounce: bounce).delay(Double(index) * stagger)
            ? .smooth(duration: duration).delay(Double(index) * stagger)
            : .smooth(duration: hideDuration)
    }

    /// How far the item is moved from its place, and how blurred it is, while it is hidden: only the style's own.
    fileprivate var hiddenOffset: CGFloat { style == .rise && !isOpen ? distance : 0 }
    fileprivate var hiddenBlur: CGFloat { style == .blur && !isOpen ? blurRadius : 0 }
}

extension View {
    /// Fades and scales in, and either slides up from below its place or clears from a blur (the overlay's `revealStyle`),
    /// with the animation the overlay gives its `index`.
    func reveal(_ reveal: OverlayReveal, index: Int) -> some View {
        self
            .opacity(reveal.isOpen ? 1 : 0)
            .scaleEffect(reveal.isOpen ? 1 : 0.9)
            .offset(y: reveal.hiddenOffset)
            .blur(radius: reveal.hiddenBlur)
            .animation(reveal.animation(index: index), value: reveal.isOpen)
    }

    /// Comes out of a blur, fading and scaling in, as it is first drawn: for what is only shown once something has been fetched, which
    /// would otherwise pop in a moment after its page.
    func revealsWhenAppearing() -> some View {
        modifier(RevealWhenAppearing())
    }
}

private struct RevealWhenAppearing: ViewModifier {
    @State private var isOpen = false

    func body(content: Content) -> some View {
        content
            .reveal(OverlayReveal(isOpen: isOpen, style: .blur), index: 0)
            .onAppear { isOpen = true }
    }
}

/// A layer over a screen that blurs its own content while this is open (the screen does the blurring): the
/// content is stacked up from the bottom of the screen, each item rising into place one after another.
/// A tap anywhere else, or a swipe down, closes it. Used by the receive screen and the send flow.
///
///     RevealOverlay(isOpen: isOpen, topInset: top, bottomInset: bottom, onClose: close) { reveal in
///         Something().reveal(reveal, index: 0)
///         SomethingElse().reveal(reveal, index: 1)
///     }
struct RevealOverlay<Content: View>: View {
    let isOpen: Bool
    /// Space kept clear at the top of the screen: the content never reaches up into it.
    let topInset: CGFloat
    /// The screen's bottom safe area. The content sits above it.
    let bottomInset: CGFloat
    /// Space kept clear at each side, on top of the usual padding: the side status bar and camera, or, when the
    /// open display is in two sections, the section the overlay isn't in. 0 on other iPhones.
    var leadingInset: CGFloat = 0
    var trailingInset: CGFloat = 0
    /// Whether a swipe down closes the overlay. Turn it off to leave a tap anywhere else, or the content's own
    /// buttons, as the only ways to close it.
    var swipeToClose = true
    /// How the content comes in. See `OverlayReveal.Style`.
    var revealStyle = OverlayReveal.Style.rise
    let onClose: () -> Void
    @ViewBuilder let content: (OverlayReveal) -> Content

    // Swipe down to close, like a sheet: the overlay follows the finger, and is closed or put back on release.
    /// How far the overlay has been dragged down.
    @State private var dragOffset: CGFloat = 0
    /// How far down it has to be when released to close, or how far a flick is predicted to carry it.
    private let closeSwipeDistance: CGFloat = 100
    private let closeSwipePredictedDistance: CGFloat = 300
    /// A touch that moves less than this is a tap, not a swipe.
    private let tapMovementLimit: CGFloat = 10

    private var overlayReveal: OverlayReveal { OverlayReveal(isOpen: isOpen, style: revealStyle) }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            content(overlayReveal)
                // Alongside the content's own gestures, so its buttons still work. A drag has to move a little
                // before it counts, which is also why this never closes on a tap.
                .simultaneousGesture(
                    closeGesture(minimumDistance: 10, coordinateSpace: .global),
                    including: swipeToClose ? .all : .subviews
                )
        }
        .padding(.horizontal, UISettings.spacingXS)
        .padding(.leading, leadingInset)
        .padding(.trailing, trailingInset)
        .padding(.top, topInset)
        .padding(.bottom, bottomInset + UISettings.spacingXS)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .offset(y: dragOffset)
        // A tap or a swipe down on anything that isn't a button or other gesture closes the overlay. The gesture is
        // only here, behind everything, so the content is left to its own gestures.
        .background {
            Color.clear
                .contentShape(.rect)
                .gesture(closeGesture(minimumDistance: 0, coordinateSpace: .local))
        }
        // After a swipe closed it, it has been left down where it was let go. Once it has faded out it goes back up
        // unseen, so the next opening starts from the usual place. It has to happen while closed: resetting it
        // as it opens would displace the first frames of the reveal.
        .task(id: isOpen) {
            if !isOpen {
                try? await Task.sleep(for: .seconds(overlayReveal.hideDuration + 0.1))
                guard !Task.isCancelled else { return }
            }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { dragOffset = 0 }
        }
        // Closed, it is invisible and must not catch taps meant for the screen below.
        .allowsHitTesting(isOpen)
        .accessibilityHidden(!isOpen)
    }

    /// Dragging down moves the overlay with the finger from the first touch; letting go far enough down closes it.
    /// Dragging back up brings it back, and the decision is made where it is let go, so going down and up again
    /// doesn't close it. A touch that hardly moved is a tap, which closes it too. (One gesture does both, because
    /// a zero-distance drag would otherwise swallow the taps.)
    /// The content moves with the finger, so its drag is measured in the screen's coordinates: measured in the
    /// content's own, the movement would shrink the translation it is following.
    private func closeGesture(minimumDistance: CGFloat, coordinateSpace: CoordinateSpace) -> some Gesture {
        DragGesture(minimumDistance: minimumDistance, coordinateSpace: coordinateSpace)
            .onChanged { value in
                guard swipeToClose else { return }
                dragOffset = max(value.translation.height, 0)
            }
            .onEnded { value in
                let height = max(value.translation.height, 0)
                let isTap = hypot(value.translation.width, value.translation.height) < tapMovementLimit
                if isTap
                    || (swipeToClose && height > closeSwipeDistance)
                    || (swipeToClose && height > 0 && value.predictedEndTranslation.height > closeSwipePredictedDistance) {
                    onClose()
                } else {
                    withAnimation(.spring(duration: 0.4, bounce: 0.1)) { dragOffset = 0 }
                }
            }
    }
}
