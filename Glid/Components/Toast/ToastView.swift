//
//  ToastView.swift
//  Glid
//

import SwiftUI

/// What the toast window shows: the current toast, at the top or the bottom of the screen.
struct ToastHost: View {
    private let center = ToastCenter.shared
    private let indicator = OfflineIndicator.shared

    var body: some View {
        ZStack {
            if let toast = center.current {
                ToastView(toast: toast, onClose: center.dismiss)
                    .id(toast.id)
                    // Inside the safe area, so it clears the status bar and the home indicator, and the keyboard, as the window's
                    // own safe area rises with it.
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: toast.position == .top ? .top : .bottom)
                    // At the top it sits where the offline pill does, and goes lower with it while a full-height sheet is open.
                    .padding(.top, toast.position == .top ? indicator.topOffset : 0)
                    .padding(.top, toast.position == .top ? -2 : 0)
                    .animation(.smooth(duration: 0.4), value: indicator.isLowered)
                    .padding(.bottom, toast.position == .bottom ? UISettings.spacingXS : 0)
                    .transition(.toastSlide(from: toast.position))
            }
        }
    }
}

/// The toast from the design: a dot in the colour of what it is about, the message, and a button to close it. Swiped toward the
/// edge it came from, it goes away.
struct ToastView: View {
    let toast: Toast
    let onClose: () -> Void

    /// How far the finger has moved it.
    @State private var drag: CGFloat = 0

    /// Which way is "away": up for a toast at the top, down for one at the bottom.
    private var awayDirection: CGFloat { toast.position == .top ? -1 : 1 }

    /// How far, or how fast (as where it would end up), it has to be swiped to go.
    private let dismissDistance: CGFloat = 40
    private let dismissPredictedDistance: CGFloat = 120
    /// How much of a swipe the other way it follows: a little, so it feels attached.
    private let resistance: CGFloat = 0.15

    var body: some View {
        HStack(spacing: UISettings.spacingLarge) {
            Circle()
                .fill(toast.kind.color)
                .frame(width: UISettings.sizeXS, height: UISettings.sizeXS)
                .accessibilityHidden(true)
            Text(toast.message)
                .appFont(.small)
                .foregroundStyle(.white.opacity(0.8))
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onClose) {
                AppIcon("cross")
                    .foregroundStyle(.white)
                    // Easier to hit than the icon is big.
                    .contentShape(Rectangle().inset(by: -UISettings.spacingSmall))
            }
            .accessibilityLabel("Close")
        }
        .padding(.leading, UISettings.spacingLarge)
        .padding(.trailing, UISettings.spacingLarge)
        .padding(.vertical, UISettings.spacingXL)
        .background(.black.opacity(UISettings.blackOpacity), in: RoundedRectangle(cornerRadius: UISettings.cornerRadiusL))
        .overlay {
            RoundedRectangle(cornerRadius: UISettings.cornerRadiusL)
                .strokeBorder(.white.opacity(0.2), lineWidth: 1)
        }
        // The design's drop shadow: black at 25%, blurred by 24 (a radius of 12), 14 down.
        .shadow(color: .black.opacity(0.25), radius: 12, x: 0, y: 14)
        // Where it is, for the window to know which touches are the toast's (see `ToastCenter.toastFrame`).
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { ToastCenter.shared.toastFrame = $0 }
        .padding(.horizontal, UISettings.spacingSmall)
        .offset(y: drag)
        .gesture(swipe)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Close", onClose)
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                let along = value.translation.height * awayDirection
                drag = (along > 0 ? along : along * resistance) * awayDirection
            }
            .onEnded { value in
                let along = value.translation.height * awayDirection
                let predicted = value.predictedEndTranslation.height * awayDirection
                if along > dismissDistance || predicted > dismissPredictedDistance {
                    onClose()
                } else {
                    withAnimation(ToastCenter.animation) { drag = 0 }
                }
            }
    }
}

extension AnyTransition {
    /// In from the edge the toast sits at, and back out to it, fading as it goes.
    static func toastSlide(from position: ToastPosition) -> AnyTransition {
        .modifier(
            active: ToastSlide(
                offset: position == .top ? -ToastSlide.distance : ToastSlide.distance,
                opacity: 0,
                scale: ToastSlide.hiddenScale
            ),
            identity: ToastSlide(offset: 0, opacity: 1, scale: 1)
        )
    }
}

/// How far a toast is from its place while it comes in or goes out, how visible it is, and how big.
private struct ToastSlide: ViewModifier {
    /// Further than a toast and the safe area are tall, so it is off the screen.
    static let distance: CGFloat = 220
    /// How small it is, as a share of its size, when it is out of sight: it grows to its size as it comes in, and shrinks as it goes.
    static let hiddenScale: CGFloat = 0.8

    let offset: CGFloat
    let opacity: Double
    let scale: CGFloat

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .offset(y: offset)
            .opacity(opacity)
    }
}
