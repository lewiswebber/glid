//
//  ImportWalletsView.swift
//  Glid
//

import SwiftUI

/// The wallets of the iCloud backup that was opened, to pick which to bring back to this phone. The ones on the phone already can't be
/// picked; every other one is, to begin with. Whether a wallet was removed from a phone before isn't said: it is in the backup, and that is
/// all the person needs to choose by.
struct ImportWalletsView: View {
    let entries: [BackupContents.Entry]
    let onRestore: ([BackupContents.Entry]) -> Void

    @State private var picked: Set<String>
    @Environment(\.isShortScreen) private var isShort

    init(entries: [BackupContents.Entry], onRestore: @escaping ([BackupContents.Entry]) -> Void) {
        self.entries = entries
        self.onRestore = onRestore
        _picked = State(initialValue: Set(entries.filter { !Self.isHere($0) }.map(\.id)))
    }

    /// Whether the wallet is on this phone already. The mock's phone has the samples under the same ids, so it shows none as here.
    private static func isHere(_ entry: BackupContents.Entry) -> Bool {
        DevSettings.dataSource == .live && WalletStore.shared.wallets.contains { $0.id == entry.id }
    }

    private var chosen: [BackupContents.Entry] { entries.filter { picked.contains($0.id) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                StepHeading(title: "Choose wallets to restore", message: "Pick the wallets to bring back to this phone.")

                card
                    .padding(.top, StepLayout.headingGap(isShort: isShort))
            }
            .stepContent()
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        // The card is wider than the content, reaching almost to the edges of the screen.
        .scrollClipDisabled()
        // The button rides at the bottom, over the list.
        .safeAreaInset(edge: .bottom) {
            PillButton(buttonTitle, style: .black, size: .large) { onRestore(chosen) }
                .disabled(chosen.isEmpty)
                .opacity(chosen.isEmpty ? 0.5 : 1)
                .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: chosen.isEmpty)
                .stepContent()
                .padding(.bottom, StepLayout.bottomInset(isShort: isShort))
        }
    }

    private var buttonTitle: LocalizedStringKey {
        chosen.count == 1 ? "Restore wallet" : "Restore \(chosen.count) wallets"
    }

    private var card: some View {
        VStack(spacing: UISettings.spacingMedium) {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                if index > 0 { RowDivider() }
                row(entry)
            }
        }
        // Black on the light card, white on the dark one, as in the transactions: the device's scheme, not the flow's colour.
        .foregroundStyle(Color.primary)
        .environment(\.iconsAreDark, nil)
        .managerCard(widerThanText: true)
    }

    private func row(_ entry: BackupContents.Entry) -> some View {
        let isHere = Self.isHere(entry)
        let look = entry.appearance.resolved
        return Button {
            guard !isHere else { return }
            if picked.contains(entry.id) { picked.remove(entry.id) } else { picked.insert(entry.id) }
        } label: {
            HStack(spacing: UISettings.spacingMedium) {
                WalletThumbnail(name: entry.name, theme: look.theme, variant: look.variant)
                    .frame(width: WalletManagerLayout.circleSize, height: WalletManagerLayout.circleSize)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: entry.name)
                    if isHere {
                        Text("Already on this phone")
                            .foregroundStyle(Color.primary.opacity(0.5))
                    }
                }
                .appFont(.small)
                Spacer(minLength: 0)
                AppIcon("checkmark")
                    .opacity(picked.contains(entry.id) ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .opacity(isHere ? 0.5 : 1)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(picked.contains(entry.id) ? .isSelected : [])
    }
}
