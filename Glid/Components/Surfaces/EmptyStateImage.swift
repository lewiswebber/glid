//
//  EmptyStateImage.swift
//  Glid
//

import SwiftUI

/// The picture of an empty state: the `BackupsEmpty` image inside a dashed frame. Used where there is nothing to show
/// (no iCloud backups, no wallet, no contacts). It is drawn in the flow's text colour (`stepForeground`: white unless the flow is on a light
/// surface, like the wallet manager).
struct EmptyStateImage: View {
    @Environment(\.stepForeground) private var foreground

    private let size = UISettings.sizeXL + UISettings.sizeMedium
    private let line: CGFloat = 2
    private let dash: [CGFloat] = [12, 12]

    var body: some View {
        Image("BackupsEmpty")
            .renderingMode(.template)
            .foregroundStyle(foreground)
            .frame(width: size, height: size)
            .overlay {
                RoundedRectangle(cornerRadius: UISettings.spacingSmall)
                    .strokeBorder(foreground, style: StrokeStyle(lineWidth: line, dash: dash))
            }
            .accessibilityHidden(true)
    }
}
