//
//  StepLayout.swift
//  Glid
//

import SwiftUI

/// What the screens of a step flow share, so they line up as they slide past each other.
enum StepLayout {
    /// The content's inset from the screen edge.
    static let contentInset = UISettings.spacingXL
    /// The gap between the `StepHeader` and a screen's heading, and between a heading and what follows it. Less on a short
    /// screen (`isShortScreen`), as the other gaps here that take `isShort` are.
    static func headingGap(isShort: Bool) -> CGFloat {
        isShort ? UISettings.spacingLarge : UISettings.spacingXL * 2
    }
    /// The gap between the line of a `LoadingProgressView` and the percentage under it: the room a step's header and back arrow
    /// take, less than that on a short screen.
    static func progressGap(isShort: Bool) -> CGFloat {
        isShort ? UISettings.spacingXL : UISettings.spacingXL * 2 + UISettings.spacingLarge
    }
    /// How far short of the right edge a `LoadingProgressView`'s message wraps.
    static let progressMessageTrailing = UISettings.spacingXL + UISettings.spacingLarge
    /// The gap between a heading and the field under it.
    static func fieldGap(isShort: Bool) -> CGFloat {
        isShort ? UISettings.spacingLarge : UISettings.spacingXL * 2 - UISettings.spacingMedium
    }
    /// The gap between a button that rides on the keyboard and the keyboard.
    static func keyboardGap(isShort: Bool) -> CGFloat {
        isShort ? UISettings.spacingLarge : UISettings.spacingMedium
    }
    /// The back arrow's distance from the top safe area when there is no `StepHeader` (the import screens): the
    /// same as the header's, whose 1pt line is left out.
    static let backButtonTop = UISettings.spacingXL + UISettings.spacingMedium
    /// Space between the bottom buttons and the bottom safe area. A short screen's display (a folding iPhone's) has no home
    /// indicator to keep clear of, so it gets more.
    static func bottomInset(isShort: Bool) -> CGFloat {
        isShort ? UISettings.spacingLarge : UISettings.spacingXS
    }
    /// The paragraphs' tightening, as a fraction of their font size.
    static let paragraphTracking = -0.04
}
