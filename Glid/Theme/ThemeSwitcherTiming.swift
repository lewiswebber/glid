//
//  ThemeSwitcherTiming.swift
//  Glid
//
//  Created by Lewis Webber on 30/10/2026.
//

import SwiftUI

/// How long the theme switcher takes. Change them here.
enum ThemeSwitcherTiming {
    /// The wallet screen zooming out to the preview.
    static let openDuration = 0.5
    /// The preview zooming back in to the wallet screen.
    static let closeDuration = 0.3
    /// The texts and icons of the skeleton fading out as it opens, and back in as it closes. Quicker than the zoom, so
    /// they are gone before it ends.
    static let openSkeletonFadeDuration = openDuration / 2
    static let closeSkeletonFadeDuration = closeDuration / 2
    /// Small changes in the switcher: a swipe springing back, and the sheet's tab and variant names changing. A
    /// variant's fade is `Theme.variantFadeDuration`.
    static let themeChangeDuration = 0.2
    /// How long the appearance's name stays up in place of the wallet's name, after it has faded in.
    static let appearanceNoticeDuration = 1.5
    /// The whole screen fading from light to dark or back, when the appearance is changed.
    static let appearanceFadeDuration = 0.3
    /// A swipe settling on the next or previous wallet.
    static let themePageDuration = 0.35
    /// The sheet springing back after a drag down that wasn't enough to close the switcher.
    static let editSheetDuration = 0.35
}

private struct SkeletonFade: ViewModifier {
    @Environment(\.isSkeleton) private var isSkeleton

    func body(content: Content) -> some View {
        content
            .opacity(isSkeleton ? 0 : 1)
            .animation(
                .smooth(duration: isSkeleton
                    ? ThemeSwitcherTiming.openSkeletonFadeDuration
                    : ThemeSwitcherTiming.closeSkeletonFadeDuration),
                value: isSkeleton
            )
    }
}

extension View {
    /// Fades out while the wallet screen is a skeleton, as in the theme switcher, leaving the shape around it.
    func fadesInSkeleton() -> some View {
        modifier(SkeletonFade())
    }
}
