//
//  AppIcon.swift
//  Glid
//

import SwiftUI

/// An icon of the set in `Assets.xcassets/Icons`, at the size of the other icons, in the foreground colour.
///
/// A thin icon looks faint when it is dark on a light surface, so there it uses the icon's `_bold` version, if the set has
/// one (`plus` → `plus_bold`; `copy` has none, and stays as it is). That is when the icon is dark: in light mode, on the
/// surface's colour scheme, or when a step flow's text is dark (see `iconsAreDark`). White icons on dark surfaces keep
/// the thin ones, which read well there. So an icon is just `AppIcon("plus")`, wherever it goes.
struct AppIcon: View {
    let name: String
    var size = UISettings.sizeSmall

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.iconsAreDark) private var iconsAreDark

    init(_ name: String, size: CGFloat = UISettings.sizeSmall) {
        self.name = name
        self.size = size
    }

    /// The version of the icon to draw. Looked up once for each icon, as the check for a `_bold` one isn't free.
    private static var boldNames: [String: String] = [:]

    private static func boldName(of name: String) -> String {
        if let cached = boldNames[name] { return cached }
        let bold = name + "_bold"
        let resolved = name.hasSuffix("_bold") || UIImage(named: bold) == nil ? name : bold
        boldNames[name] = resolved
        return resolved
    }

    var body: some View {
        let isDark = iconsAreDark ?? (colorScheme == .light)
        Image(isDark ? Self.boldName(of: name) : name)
            .renderingMode(.template)
            .resizable()
            .frame(width: size, height: size)
            // Always a picture beside words or in a button that has its own label: left alone, VoiceOver reads the asset's file name.
            .accessibilityHidden(true)
    }
}

extension EnvironmentValues {
    /// Whether the icons here are dark (so on a light surface), which decides whether `AppIcon` is bold. Nil, the usual,
    /// follows the colour scheme: light mode has dark icons. Set where that isn't so: a step flow that has white text
    /// in light mode (the launch onboarding, the send flow), and glass, whose own scheme is the one that counts.
    @Entry var iconsAreDark: Bool?
}
