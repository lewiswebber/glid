//
//  ScreenSpace.swift
//  Glid
//

import SwiftUI

extension EnvironmentValues {
    /// Whether the screen is a short one (`UISettings.shortScreenHeight`). Set once at the root by `readsScreenSpace()`,
    /// from the whole display, so the keyboard doesn't change it.
    @Entry var isShortScreen = false
}

extension View {
    /// Measures the display's height and sets `isShortScreen` for everything inside.
    func readsScreenSpace() -> some View {
        modifier(ScreenSpaceModifier())
    }

    /// Caps the width at `UISettings.maxFlowWidth` and centres it on the display, edge to edge (not between the safe areas),
    /// over the fold too on a folding iPhone's open display. On a display narrower than that it only keeps clear of the
    /// safe area, or with `isSymmetric` of the larger side's on both, to centre on the display. Fills what it is given.
    func flowWidth(isEnabled: Bool = true, isSymmetric: Bool = false) -> some View {
        modifier(FlowWidthModifier(isEnabled: isEnabled, isSymmetric: isSymmetric))
    }
}

/// How the screens of a flow are fitted to the display's width.
enum FlowWidth {
    /// How far in from each edge of the display a flow's content is when the display is wider than
    /// `UISettings.maxFlowWidth`, so that it is centred edge to edge; 0 when it isn't.
    static func margin(displayWidth: CGFloat) -> CGFloat {
        max((displayWidth - UISettings.maxFlowWidth) / 2, 0)
    }
}

private struct ScreenSpaceModifier: ViewModifier {
    @State private var isShort = false

    func body(content: Content) -> some View {
        content
            .environment(\.isShortScreen, isShort)
            .background {
                // The reader ignores the safe area, keyboard included, so it is always the display's size.
                Color.clear
                    .ignoresSafeArea()
                    .onGeometryChange(for: Bool.self) { $0.size.height < UISettings.shortScreenHeight } action: { isShort = $0 }
            }
    }
}

private struct FlowWidthModifier: ViewModifier {
    let isEnabled: Bool
    let isSymmetric: Bool

    func body(content: Content) -> some View {
        // Measured by a reader, not into state, so a screen that comes back is right from its first frame.
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            // The room each side keeps clear, measured from the display's edges: the cap's margin when the display is wider
            // than that, else the safe area (the larger of the two on both sides when symmetric, to centre on the display).
            let margin = isEnabled ? FlowWidth.margin(displayWidth: proxy.size.width + insets.leading + insets.trailing) : 0
            let safe = isSymmetric ? max(insets.leading, insets.trailing) : nil
            let leading = max(margin, safe ?? insets.leading) - insets.leading
            let trailing = max(margin, safe ?? insets.trailing) - insets.trailing
            content
                .padding(.leading, leading)
                .padding(.trailing, trailing)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }
}
