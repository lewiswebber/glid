//
//  RemovalSheet.swift
//  Glid
//

import SwiftUI

/// The sheet that asks before something is taken away for good: an iCloud backup, or the keys of a wallet kept on this iPhone. A warning
/// icon, what is asked about, what it means, and a button that does it (which `onRemove` asks for Face ID, Touch ID or the PIN before it
/// does). Cancel, or a swipe down, leaves things as they are.
struct RemovalSheet: View {
    /// The wallet's variant, for the sheet's glass (a sheet doesn't get it from the environment).
    let variant: ThemeVariant
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    let buttonTitle: LocalizedStringKey
    let onRemove: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PinNoticeSheet(
            variant: variant,
            icon: .warning,
            title: title,
            message: message,
            buttonTitle: buttonTitle,
            onButton: onRemove,
            secondaryTitle: "Cancel",
            onSecondary: { dismiss() },
            canDragAway: true,
            hasTightBottom: true
        )
    }
}
