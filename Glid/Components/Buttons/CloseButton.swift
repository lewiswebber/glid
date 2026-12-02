//
//  CloseButton.swift
//  Glid
//
//  Created by Lewis Webber on 30/10/2026.
//

import SwiftUI

/// The close button: a circle with a cross, used wherever something is closed. The cross is always the same;
/// the button around it is a `PillButton`, so it takes the same options for its look.
///
///     CloseButton(action: close)
///     CloseButton(style: .black, size: .large, action: close)
struct CloseButton: View {
    var style: GlassStyle = .automaticTint
    var size: PillSize = .xl
    let action: () -> Void

    var body: some View {
        PillButton(icon: .close, accessibilityLabel: "Close", style: style, size: size, action: action)
    }
}
