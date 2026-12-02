//
//  EmptyStateImage.swift
//  Glid
//

import SwiftUI

/// The picture of an empty state: the `BackupsEmpty` image inside a dashed frame. Used where there is nothing to show
/// (no iCloud backups, no wallet).
struct EmptyStateImage: View {
    private let size = UISettings.sizeXL + UISettings.sizeMedium
    private let line: CGFloat = 2
    private let dash: [CGFloat] = [12, 12]

    var body: some View {
        Image("BackupsEmpty")
            .frame(width: size, height: size)
            .overlay {
                RoundedRectangle(cornerRadius: UISettings.spacingSmall)
                    .strokeBorder(.white, style: StrokeStyle(lineWidth: line, dash: dash))
            }
            .accessibilityHidden(true)
    }
}
