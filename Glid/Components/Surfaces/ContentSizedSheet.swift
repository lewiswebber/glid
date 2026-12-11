//
//  ContentSizedSheet.swift
//  Glid
//

import SwiftUI

extension View {
    /// Makes the content of a system sheet (`.sheet`) as the app's sheets are: as tall as it is, with the drag indicator and
    /// the glass in the wallet's variant. Put it last, after the content's own padding, which counts towards the height.
    ///
    /// The variant is passed in, and set on the background itself: a sheet's background is built outside the sheet's
    /// content, and doesn't get the variant from the environment (it fell back to blue).
    ///
    /// With `isDismissable` off the sheet can't be dragged away and has no indicator: only the content's own button closes it.
    ///
    /// With `staysOverLock` it isn't hidden by the lock (see `fadesForPrivacy`): for a sheet meant to be seen over the PIN screen.
    ///
    /// Keep it clear of the top of the screen: a sheet that reaches it is turned opaque by the system once it is open, and the glass is lost.
    func contentSizedSheet(variant: ThemeVariant, isDismissable: Bool = true, staysOverLock: Bool = false) -> some View {
        modifier(ContentSizedSheetModifier(variant: variant, isDismissable: isDismissable, staysOverLock: staysOverLock))
    }
}

private struct ContentSizedSheetModifier: ViewModifier {
    let variant: ThemeVariant
    let isDismissable: Bool
    let staysOverLock: Bool

    /// How tall the content is, and how much room the screen keeps free at the bottom: the sheet is as tall as both.
    @State private var contentHeight: CGFloat = 0
    @State private var bottomInset: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let cover = PrivacyCover.shared

    /// The sheet's height once the content has been measured, and the half-height detent until then.
    private var detent: PresentationDetent {
        contentHeight > 0 ? .height((contentHeight + bottomInset).rounded()) : .medium
    }

    func body(content: Content) -> some View {
        content
            // A sheet taller than the screen has its top cut off and reaches the status bar: the transaction details, the tallest, did at
            // the first accessibility size.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            // The height measured is the one the sheet proposed (a half sheet at first), so text that needs more room was cut short
            // to fit it and never asked for it. Past the default text size the content says how tall it wants to be.
            .fixedSize(horizontal: false, vertical: dynamicTypeSize > .large)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomInset = $0 }
            // A sheet is not part of the step flow that opened it, and its text is in its own colour (a step flow's is white by default), whatever it
            // shows: the wallet manager's rows read `stepForeground`.
            .environment(\.stepForeground, .primary)
            // While the app is hidden for privacy everything about the sheet goes: what is on it, its glass and its indicator.
            .fadesForPrivacy(staysOverLock: staysOverLock)
            .presentationDetents([detent])
            .presentationDragIndicator((staysOverLock ? cover.isForced : cover.isHidden) || !isDismissable ? .hidden : .visible)
            .interactiveDismissDisabled(!isDismissable)
            .presentationBackground {
                GlassBackground(shape: Rectangle())
                    .environment(\.themeVariant, variant)
                    .fadesForPrivacy(staysOverLock: staysOverLock)
            }
    }
}
