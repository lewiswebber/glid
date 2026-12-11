//
//  SendContactsView.swift
//  Glid
//

import SwiftUI

/// The send flow's list of contacts, built like the display currency page: each with its initials, name and address (the person's other wallets first, as "My wallet: Personal"), and a search bar at the
/// bottom, above the keyboard (the flow lifts itself for it), that filters as it is typed in and is focused as the step comes in. A tap goes back
/// to the address at once, with `onPick` giving the contact's.
struct SendContactsView: View {
    /// The person's other wallets (`Contact(ownWallet:)`), which come first.
    let ownWallets: [Contact]
    let onPick: (Contact) -> Void

    private let store = ContactStore.shared
    @State private var query = ""
    @FocusState private var searchIsFocused: Bool
    @State private var pickedID: Contact.ID?
    /// Counts the picks, for the haptic.
    @State private var pickCount = 0
    /// How tall the search bar is with the space around it, which the list keeps clear of.
    @State private var searchBarHeight: CGFloat = 0

    private var matches: [Contact] {
        ownWallets.filter { $0.matches(query) } + store.contacts(matching: query)
    }

    var body: some View {
        ScrollView {
            if store.listed.isEmpty && ownWallets.isEmpty {
                note("You haven't saved any contacts yet.")
            } else if matches.isEmpty {
                note("No contacts found")
            } else {
                LazyVStack(spacing: UISettings.spacingMedium) {
                    ForEach(Array(matches.enumerated()), id: \.element.id) { index, contact in
                        if index > 0 { RowDivider() }
                        row(contact)
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        // Room between the header and the first contact; the list fades out over the header's gap, not a hard cut.
        .contentMargins(.top, UISettings.spacingXL, for: .scrollContent)
        .contentMargins(.bottom, searchBarHeight, for: .scrollContent)
        .fadesAtScrollEdges()
        .stepContent()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) {
            SearchBar(text: $query, isFocused: $searchIsFocused)
                .padding(.top, UISettings.spacingSmall)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { searchBarHeight = $0 }
                .stepContent()
        }
        .sensoryFeedback(.selection, trigger: pickCount)
        // The search is what the step is for: its keyboard comes up as it does.
        .task { await focusWhenReady($searchIsFocused) }
    }

    private func row(_ contact: Contact) -> some View {
        WalletManagerRow(
            verbatim: contact.displayName,
            contact.address.abbreviated(prefix: 4, suffix: 4),
            accessory: .checkmark(isOn: contact.id == pickedID)
        ) {
            guard pickedID == nil else { return }
            pickedID = contact.id
            pickCount += 1
            searchIsFocused = false
            onPick(contact)
        } leading: {
            ContactAvatar(contact: contact)
        }
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .appFont(.small, weight: .light)
            .stepText(0.5)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, UISettings.spacingXL)
    }
}
