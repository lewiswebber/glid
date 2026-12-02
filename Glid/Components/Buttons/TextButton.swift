//
//  TextButton.swift
//  Glid
//

import SwiftUI

/// A button that is just its title, with no glass: the secondary choice under a `PillButton`. It is as tall as a
/// pill of the same size, so the two line up, and fills the available width.
struct TextButton: View {
    private let title: LocalizedStringKey
    private let size: PillSize
    private let action: () -> Void

    init(_ title: LocalizedStringKey, size: PillSize = .large, action: @escaping () -> Void) {
        self.title = title
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .appFont(.small)
                .textCase(.uppercase)
                // As far as the title of the pill above it grows, and no further, so the two read as the same size.
                .dynamicTypeSize(...PillButton.largestTitleSize)
                .frame(maxWidth: .infinity)
                .frame(height: size.height)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.primary)
    }
}
