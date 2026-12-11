//
//  ContactIconButton.swift
//  Glid
//

import SwiftUI

/// A small circular button with an icon, on a flat fill: the icon keeps its size and gets room around it. `name` is an icon of the set (`copy`)
/// or an SF Symbol.
struct ContactIconButton: View {
    let name: String
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if name == "copy" {
                    AppIcon(name)
                } else {
                    Image(systemName: name)
                        .font(.system(size: UISettings.fontRegular))
                        .frame(width: UISettings.sizeSmall, height: UISettings.sizeSmall)
                }
            }
            .padding(UISettings.spacingSmall)
            .background { FlatBackground(shape: Circle()) }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
