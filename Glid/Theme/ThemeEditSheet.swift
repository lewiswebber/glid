//
//  ThemeEditSheet.swift
//  Glid
//
//  Created by Lewis Webber on 01/11/2026.
//

import SwiftUI

/// The sheet at the bottom of the theme switcher, up for as long as it is open, to change a wallet's look. A tab for each theme
/// sits at the top, and under it the theme's variants, side by side, each drawn as the theme in that variant's
/// colours. A choice is applied to the wallet at once, so the preview above shows it. Dragging the sheet down closes
/// the switcher.
struct ThemeEditSheet: View {
    let wallet: Wallet
    /// Reports the sheet's height, from the bottom of the screen. It is as tall as its content, so the screen above
    /// knows how much room is left for the preview.
    @Binding var height: CGFloat
    /// The tint over the glass. It is the wallet's variant's, but changed by the screen along with the wallet or variant
    /// that is changing, so that it fades in the same animation instead of after it.
    let tintColor: Color
    let onPickTheme: (Theme) -> Void
    let onPickVariant: (ThemeVariant) -> Void
    /// The theme the tabs and thumbnails show. Set by the screen like the variant, so they change with the swipe or the
    /// choice, the thumbnails fading from one theme's to the next.
    let selectedTheme: Theme
    /// The variant the ring is on. Like the tint, it is set by the screen along with each change of the middle wallet
    /// or of its variant, in the same animation, so the ring moves with the swipe or the choice instead of after it.
    /// Every theme has the same variants, so the ring is already in place when the sheet changes to the next wallet.
    let selectedVariantID: String
    let onClose: () -> Void

    /// How far the sheet has been dragged down.
    @State private var dragOffset: CGFloat = 0
    /// The width the variants are shown in, which they are centred in when they take less (they scroll when they take more).
    @State private var optionsWidth: CGFloat = 0
    /// The device's light or dark mode. The sheet's own glass is always dark, so its content reads a dark one; the
    /// thumbnails are put back to this, to show the colours the wallet will have.
    @Environment(\.colorScheme) private var deviceColorScheme

    /// How far down it has to be dragged, or how fast flicked, to be put away.
    private let closeDragDistance: CGFloat = 100

    /// How strong the variant's tint is over the glass.
    private let tintOpacity = 0.15

    /// The gap between a circle and the ring round the selected one.
    private let ringGap = UISettings.spacingXS / 2

    var body: some View {
        VStack(spacing: UISettings.spacingLarge) {
            DragHandle()

            tabs

            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: UISettings.spacingMedium) {
                    ForEach(selectedTheme.variants, id: \.id) { variant in
                        option(variant)
                    }
                }
                .padding(.horizontal, UISettings.spacingLarge)
                // Room for the ring round the selected circle.
                .padding(.vertical, ringGap + 1)
                .frame(minWidth: optionsWidth)
            }
            .scrollIndicators(.hidden)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { optionsWidth = $0 }
        }
        .padding(.top, UISettings.spacingSmall)
        // From the bottom of the thumbnails' names to the bottom edge of the display.
        .padding(.bottom, UISettings.spacingXL)
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .glassColorScheme(.dark)
        .foregroundStyle(.white)
        .background {
            // The tint is laid over the glass as a fill of its own instead of being the glass's tint, which doesn't
            // fade from one colour to another.
            let shape = UnevenRoundedRectangle(topLeadingRadius: UISettings.cornerRadiusL, topTrailingRadius: UISettings.cornerRadiusL)
            ZStack {
                GlassBackground(shape: shape, style: .dark)
                shape.fill(tintColor.opacity(tintOpacity))
            }
        }
        .environment(\.themeVariant, wallet.variant)
        .offset(y: dragOffset)
        .simultaneousGesture(
            DragGesture(minimumDistance: 10)
                .onChanged { value in
                    guard abs(value.translation.height) > abs(value.translation.width) else { return }
                    dragOffset = max(value.translation.height, 0)
                }
                .onEnded { value in
                    let shouldClose = value.translation.height > closeDragDistance
                        || value.predictedEndTranslation.height > closeDragDistance * 2
                    if shouldClose { onClose() }
                    withAnimation(.smooth(duration: ThemeSwitcherTiming.editSheetDuration)) { dragOffset = 0 }
                }
        )
    }

    /// One tab for each theme: the one in use is filled.
    private var tabs: some View {
        // Scrolls sideways when the tabs are wider than the screen (a small phone, or more themes), and is centred when they fit.
        ScrollView(.horizontal) {
            tabButtons
                .padding(.horizontal, UISettings.spacingLarge)
                .frame(minWidth: optionsWidth)
        }
        .scrollIndicators(.hidden)
    }

    private var tabButtons: some View {
        HStack(spacing: UISettings.spacingXS) {
            ForEach(Theme.all, id: \.id) { theme in
                let isSelected = theme.id == selectedTheme.id
                Button {
                    onPickTheme(theme)
                } label: {
                    Text(theme.name)
                        .appFont(.small)
                        .textCase(.uppercase)
                        .padding(.horizontal, UISettings.spacingLarge)
                        .padding(.vertical, UISettings.spacingMedium)
                        .background { Capsule().fill(.white.opacity(isSelected ? 0.2 : 0)) }
                        .opacity(isSelected ? 1 : 0.5)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.vertical, UISettings.spacingXS)
        .animation(.smooth(duration: ThemeSwitcherTiming.themeChangeDuration), value: selectedTheme.id)
    }

    /// A variant, drawn as the selected theme in its colours.
    private func option(_ variant: ThemeVariant) -> some View {
        let isSelected = variant.id == selectedVariantID
        return Button {
            onPickVariant(variant)
        } label: {
            VStack(spacing: UISettings.spacingSmall) {
                // A new theme's thumbnail fades in as the old one fades out.
                ZStack {
                    ThemeThumbnail(theme: selectedTheme, variant: variant)
                        .id(selectedTheme.id)
                        .transition(.opacity)
                }
                .environment(\.colorScheme, deviceColorScheme)
                .frame(width: UISettings.sizeLarge, height: UISettings.sizeLarge)
                .overlay {
                    Circle()
                        .strokeBorder(.white, lineWidth: 1)
                        .padding(-ringGap - 1)
                        .opacity(isSelected ? 1 : 0)
                }
                Text(variant.name)
                    .appFont(.tiny)
                    .textCase(.uppercase)
                    .lineLimit(1)
                    // Only the variant in use is at full strength, like the selected tab.
                    .opacity(isSelected ? 1 : 0.5)
                    .animation(.smooth(duration: ThemeSwitcherTiming.themeChangeDuration), value: isSelected)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(variant.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
