//
//  ColorBackground.swift
//  Glid
//
//  Created by Lewis Webber on 31/10/2026.
//

import SwiftUI

/// The Color theme's background: a gradient in the variant's colours, in the light or dark version that suits
/// the current colour scheme.
struct ColorBackground: View {
    let variant: ThemeVariant
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        LinearGradient(stops: stops, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Background gradient, from the top-leading corner (location 0) to the bottom-trailing corner (location 1).
    /// Lighter at the bottom-trailing corner and darker at the top-leading one; dark mode's is just darker overall.
    private var stops: [Gradient.Stop] {
        let isDark = colorScheme == .dark
        return [
            .init(color: Color(hex: 0x000000), location: -0.2),
            .init(color: isDark ? variant.darkGradientColor : variant.lightGradientColor, location: 0.5),
            .init(color: Color(hex: isDark ? 0x7C7C7C : 0xBBBBBB), location: isDark ? 0.9 : 1)
        ]
    }
}
