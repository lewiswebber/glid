//
//  RowDivider.swift
//  Glid
//

import SwiftUI

/// The 1pt line between the rows of a card (the transactions, the iCloud backups). It follows the foreground style, so
/// it is white where the text is, and fainter on dark glass, where white lines stand out more.
struct RowDivider: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Rectangle()
            .fill(.primary.opacity(colorScheme == .dark ? 0.15 : 0.25))
            .frame(height: 1)
    }
}
