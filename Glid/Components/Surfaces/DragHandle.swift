//
//  DragHandle.swift
//  Glid
//
//  Created by Lewis Webber on 28/10/2026.
//

import SwiftUI

/// The grabber at the top of a card or sheet that shows it can be dragged. It follows the foreground colour
/// (black on light glass, white on dark glass) at a low opacity. Position it and fade it where it is used.
struct DragHandle: View {
    var body: some View {
        Capsule()
            .fill(.primary.opacity(0.2))
            // As wide as the system sheet indicator (the transaction details sheet's).
            .frame(width: UISettings.sizeMedium, height: 5)
            .accessibilityHidden(true)
    }
}
