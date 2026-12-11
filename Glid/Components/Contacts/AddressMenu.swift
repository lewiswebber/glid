//
//  AddressMenu.swift
//  Glid
//

import SwiftUI

/// What goes beside an address that is shown in full or shortened: with `onAddContact`, an ellipsis whose menu adds it to the contacts (left out once a
/// contact has it) or copies it; without, only a button that copies it. It owns the haptic of the copy, so any screen showing an address puts it beside
/// it. It takes the colour of what is around it.
struct AddressMenu: View {
    let address: String
    /// Called by "Add to contacts", where the screen adds the contact itself (a transaction's details open the wallet manager on it). Nil where adding
    /// is done elsewhere (the send flow asks for it while the address is typed).
    var onAddContact: ((String) -> Void)?
    /// Changes when the address is copied, for the haptic.
    @State private var copyCount = 0
    private let contacts = ContactStore.shared

    var body: some View {
        Group {
            if let onAddContact {
                Menu {
                    if contacts.recipient(forAddress: address) == nil {
                        Button {
                            onAddContact(address)
                        } label: {
                            Label("Add to contacts", systemImage: "person.crop.circle.badge.plus")
                        }
                    }
                    Button(action: copy) {
                        Label("Copy address", systemImage: "doc.on.doc")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: UISettings.fontRegular))
                        .frame(width: UISettings.sizeSmall, height: UISettings.sizeSmall)
                        // A tap area around the icon that takes no room in the layout.
                        .contentShape(Rectangle().inset(by: -UISettings.spacingSmall))
                }
                .menuIndicator(.hidden)
                .accessibilityLabel("Address options")
            } else {
                Button(action: copy) {
                    AppIcon("copy")
                        .contentShape(Rectangle().inset(by: -UISettings.spacingSmall))
                }
                .accessibilityLabel("Copy address")
            }
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.success, trigger: copyCount)
    }

    private func copy() {
        UIPasteboard.general.string = address
        copyCount += 1
    }
}
