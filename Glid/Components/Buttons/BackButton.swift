//
//  BackButton.swift
//  Glid
//

import SwiftUI

/// The back arrow at the top left of a step screen. Its tap area is larger than the arrow, without
/// moving it.
struct BackButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PillIcon.back
                .padding(UISettings.spacingMedium)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back")
        .padding(-UISettings.spacingMedium)
    }
}
