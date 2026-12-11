//
//  WalletManagerContactsPage.swift
//  Glid
//

import SwiftUI

/// The contacts page of the wallet manager (Settings, Contacts): the saved contacts in the wallets list's rows, each with its initials in a circle, its
/// name and its address, and a round black + button at the bottom right that adds one. With none saved it says so, under the wallets.
/// A tap on a contact opens its page. The person's own wallets come first, as "My wallet: Personal" (their page only shows the payments).
struct WalletManagerContactsPage: View {
    let bottomInset: CGFloat
    /// The space above the header.
    let topInset: CGFloat
    /// Set while the list is scrolled away from its top, so a swipe down scrolls it instead of closing the sheet.
    @Binding var blocksSwipeDown: Bool
    /// The contact just added, whose row is held back while the page comes in and then animates in: set to nil when it has.
    @Binding var revealing: Contact.ID?
    let onAdd: () -> Void
    let onSelect: (Contact) -> Void
    let onBack: () -> Void

    /// How far the + button is from the screen's right edge and from the bottom safe area: close, like a corner button.
    private let buttonInset = UISettings.spacingLarge
    private let store = ContactStore.shared
    /// How long the page is seen before the new contact comes in.
    private let revealDelay = Duration.milliseconds(500)

    var body: some View {
        VStack(spacing: 0) {
            WalletManagerPageHeader(title: "Contacts", onBack: onBack)
                .padding(.bottom, WalletManagerLayout.headerGap)
                .stepContent()

            list
                .stepContent()
        }
        .padding(.top, topInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .bottomTrailing) {
            PillButton(icon: .plus, accessibilityLabel: "Add contact", style: .black, action: onAdd)
                .padding(.trailing, buttonInset)
                .padding(.bottom, bottomInset + buttonInset)
                .stepContent()
        }
        // With the iCloud backup on, the contacts other phones added are brought in as the page opens.
        .task { await ICloudBackupManager.shared.syncContacts() }
        .onDisappear { blocksSwipeDown = false }
    }

    /// The person's own wallets, then the saved contacts.
    private var allContacts: [Contact] { (store.ownWalletContacts + store.listed).filter { $0.id != revealing } }

    private var list: some View {
        ScrollViewReader { proxy in
            listContent
                // The contact just added is held back while the page comes in, then slides into its place, and the list shows it.
                .task(id: revealing) {
                    guard let id = revealing else { return }
                    try? await Task.sleep(for: revealDelay)
                    guard !Task.isCancelled else { return }
                    withAnimation(.smooth(duration: 0.5)) { revealing = nil }
                    // Into view, if the alphabet put it off the screen. A task of its own: this one ends as `revealing` changes.
                    Task {
                        try? await Task.sleep(for: .milliseconds(100))
                        withAnimation(.smooth(duration: 0.5)) { proxy.scrollTo(id, anchor: .center) }
                    }
                }
        }
    }

    private var listContent: some View {
        ScrollView {
            LazyVStack(spacing: UISettings.spacingMedium) {
                ForEach(Array(allContacts.enumerated()), id: \.element.id) { index, contact in
                    VStack(spacing: UISettings.spacingMedium) {
                        if index > 0 { RowDivider() }
                        WalletManagerRow(
                            verbatim: contact.displayName,
                            contact.address.abbreviated(prefix: 4, suffix: 4),
                            action: { onSelect(contact) }
                        ) {
                            ContactAvatar(contact: contact)
                        }
                    }
                    .id(contact.id)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)).combined(with: .offset(y: -UISettings.spacingLarge)))
                }

                if !store.listed.contains(where: { $0.id != revealing }) { noContactsNote }
            }
            .padding(.horizontal, WalletManagerLayout.inset)
            .padding(.top, UISettings.spacingXL - WalletManagerLayout.headerGap)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        // The last contact scrolls clear of the + button.
        .contentMargins(.bottom, UISettings.sizeXL + buttonInset * 2, for: .scrollContent)
        .fadesAtScrollEdges()
        .blocksSwipeDownWhenScrolled($blocksSwipeDown)
    }

    /// Under the wallets, while no contact is saved.
    private var noContactsNote: some View {
        Text("You haven't saved any contacts yet. Tap + to add one.")
            .appFont(.small, weight: .light)
            .stepText(0.5)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, UISettings.spacingXL)
    }
}
