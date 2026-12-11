//
//  WalletManagerCurrencyPage.swift
//  Glid
//

import SwiftUI

/// The display currency's page of the wallet manager: the most used currencies, then all that are supported, each with its flag, and
/// a search bar at the bottom that filters the list as it is typed in. A tap picks the currency, which shows its tick for a moment and then goes back.
struct WalletManagerCurrencyPage: View {
    /// The screen's bottom safe area and how far the sheet reaches past it: the search bar sits above both.
    let bottomInset: CGFloat
    let bottomOverhang: CGFloat
    /// The space above the header.
    let topInset: CGFloat
    /// Set while the list is scrolled away from its top, so a swipe down scrolls it instead of closing the sheet.
    @Binding var blocksSwipeDown: Bool
    let onBack: () -> Void

    @AppStorage(Currency.storageKey) private var selectedCode = Currency.defaultCode
    @State private var query = ""
    @FocusState private var searchIsFocused: Bool
    @State private var keyboardHeight: CGFloat = 0
    /// How tall the search bar is with the space around it, which the list keeps clear of.
    @State private var searchBarHeight: CGFloat = 0
    /// Counts the picks, for the haptic.
    @State private var pickCount = 0
    /// How long the tick is seen before the page goes back, in seconds.
    private let pickedHold = 0.45

    private var matches: [Currency] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return [] }
        return Currency.supported.filter {
            $0.code.localizedCaseInsensitiveContains(text) || $0.name.localizedCaseInsensitiveContains(text)
        }
    }

    private var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            WalletManagerPageHeader(title: "Display currency", onBack: onBack)
                .padding(.bottom, WalletManagerLayout.headerGap)
                .stepContent()

            ScrollView {
                VStack(alignment: .leading, spacing: UISettings.spacingXL) {
                    if isSearching {
                        if matches.isEmpty {
                            Text("No currencies found")
                                .appFont(.small, weight: .light)
                                .foregroundStyle(.primary.opacity(0.5))
                                .frame(maxWidth: .infinity)
                        } else {
                            list(matches)
                        }
                    } else {
                        list(Currency.popular)

                        VStack(alignment: .leading, spacing: UISettings.spacingXL) {
                            Text("All currencies")
                                .appFont(.small)
                                .textCase(.uppercase)
                                .foregroundStyle(.primary.opacity(0.5))

                            list(Currency.supported)
                        }
                    }
                }
                .padding(.horizontal, WalletManagerLayout.inset)
                .padding(.top, UISettings.spacingXL - WalletManagerLayout.headerGap)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .contentMargins(.bottom, searchBarHeight, for: .scrollContent)
            .fadesAtScrollEdges()
            .blocksSwipeDownWhenScrolled($blocksSwipeDown)
            .stepContent()
        }
        .padding(.top, topInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .bottom) {
            searchBar
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { searchBarHeight = $0 }
                .stepContent()
        }
        .sensoryFeedback(.selection, trigger: pickCount)
        // The search is what the page is for: its keyboard comes up as the page does.
        .task { await focusWhenReady($searchIsFocused) }
        .tracksKeyboard(height: $keyboardHeight)
        .onDisappear { blocksSwipeDown = false }
    }

    /// Currencies as rows, each with a line under it. Lazy: each has a flag.
    private func list(_ currencies: [Currency]) -> some View {
        LazyVStack(spacing: UISettings.spacingMedium) {
            ForEach(currencies) { currency in
                WalletManagerRow(
                    verbatim: currency.code,
                    currency.name,
                    accessory: .checkmark(isOn: currency.code == selectedCode)
                ) {
                    selectedCode = currency.code
                    ICloudBackupManager.shared.noteChange()
                    pickCount += 1
                    // The tick is seen for a moment, then the page goes back to Settings.
                    searchIsFocused = false
                    Task {
                        try? await Task.sleep(for: .seconds(pickedHold))
                        onBack()
                    }
                } leading: {
                    CurrencyFlag(currency: currency)
                        .frame(width: WalletManagerLayout.circleSize, height: WalletManagerLayout.circleSize)
                }
                RowDivider()
            }
        }
    }

    // MARK: Search

    private var searchBar: some View {
        SearchBar(text: $query, isFocused: $searchIsFocused)
            .padding(.horizontal, WalletManagerLayout.inset)
            // Above the keyboard while it is up, and the bottom of the screen while it isn't.
            .padding(.bottom, (keyboardHeight > 0 ? keyboardHeight : bottomInset) + bottomOverhang + UISettings.spacingSmall)
            .padding(.top, UISettings.spacingSmall)
    }
}
