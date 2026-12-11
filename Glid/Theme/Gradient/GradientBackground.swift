//
//  GradientBackground.swift
//  Glid
//

import SwiftUI

/// The Gradient theme's background: a tighter gradient from the top to the bottom in the variant's colours, like the one behind
/// the wallet creation screens, in the light or dark version that suits the current colour scheme.
struct GradientBackground: View {
    let variant: ThemeVariant
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        LinearGradient(stops: GradientBackground.stops(for: variant, isDark: colorScheme == .dark), startPoint: .top, endPoint: .bottom)
            .blur(radius: 20, opaque: true)
    }

    /// Black at the top, through the variant's colour, to grey: tuned for this theme, and the thumbnail starts from them too.
    static func stops(for variant: ThemeVariant, isDark: Bool) -> [Gradient.Stop] {
        [
            .init(color: .black, location: 0.0 ),
            .init(color: variant.darkGradientColor, location: isDark ? 0.4 : 0.3),
            .init(color: isDark ? variant.darkGradientColor : variant.lightGradientColor, location: 0.4),
            .init(color: Color(hex: isDark ? 0x777777 : 0x9F9F9F), location: 0.6)
        ]
    }
}
