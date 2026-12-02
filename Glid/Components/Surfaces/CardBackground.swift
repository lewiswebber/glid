//
//  CardBackground.swift
//  Glid
//

import SwiftUI

/// The glass of a card that opens over the wallet screen (the transactions card, the wallet manager). While the card is
/// open in light mode it has light grey over the glass, so what is written on it reads better over a bright background.
/// The grey is a fill between the glass and the content, not a tint of the glass.
struct CardBackground<S: Shape>: View {
    let shape: S
    /// Whether the card is open. The grey fades in and out with it.
    var isOpen = true
    @Environment(\.colorScheme) private var colorScheme

    /// How solid the light grey is.
    private let readabilityOpacity = 0.2

    var body: some View {
        ZStack {
            GlassBackground(shape: shape)
            shape
                .fill(Color(hex: 0xBBBBBB).opacity(readabilityOpacity))
                .opacity(isOpen && colorScheme == .light ? 1 : 0)
        }
    }
}
