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

    /// Whether the app's window is short. Asked of the window, whose height the keyboard doesn't change, not of a view: a view's height
    /// shrank while the keyboard was up, which made a tall phone look short and moved the manager's headers up.
    private static func windowIsShort(fallbackHeight: CGFloat) -> Bool {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let height = scene?.keyWindow?.bounds.height ?? fallbackHeight
        return height < UISettings.shortScreenHeight
    }

    func body(content: Content) -> some View {
        content
            .environment(\.isShortScreen, isShort)
            .background {
                // The reader ignores the safe area, keyboard included, so it is always the display's size.
                Color.clear
                    .ignoresSafeArea()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { isShort = Self.windowIsShort(fallbackHeight: $0) }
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
