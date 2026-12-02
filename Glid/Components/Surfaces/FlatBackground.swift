//
//  FlatBackground.swift
//  Glid
//

import SwiftUI

/// A faint fill in a shape, for a surface on a screen with nothing behind it (a gradient, or a screen that is blurred
/// already): black in dark mode and white in light mode. Where there is content behind, use `GlassBackground`, which
/// blurs it.
///
///     .background { FlatBackground(shape: Capsule()) }
struct FlatBackground<S: Shape>: View {
    let shape: S
    @Environment(\.colorScheme) private var colorScheme

    /// How solid the fill is.
    static var opacity: Double { 0.2 }

    var body: some View {
        shape.fill(colorScheme == .dark ? Color.black.opacity(Self.opacity) : Color.white.opacity(Self.opacity))
    }
}
