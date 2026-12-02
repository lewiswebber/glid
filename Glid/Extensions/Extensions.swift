//
//  Extensions.swift
//  Glid
//
//  Created by Lewis Webber on 26/10/2026.
//

import SwiftUI

// MARK: - Window

extension View {
    /// Sets the colour of the window behind the app's content. It shows wherever the content doesn't reach,
    /// e.g. around the screen as it zooms out behind a full-screen cover. SwiftUI has no API for it, and the
    /// default is white in light mode.
    func windowBackground(_ color: UIColor) -> some View {
        background(WindowBackgroundView(color: color))
    }
}

private struct WindowBackgroundView: UIViewRepresentable {
    let color: UIColor

    func makeUIView(context: Context) -> UIView {
        let view = WindowBackgroundUIView()
        view.color = color
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

private final class WindowBackgroundUIView: UIView {
    var color: UIColor = .black

    override func didMoveToWindow() {
        super.didMoveToWindow()
        window?.backgroundColor = color
        // The root view is white in light mode too, and it is what shows around the content as the root scales down.
        window?.rootViewController?.view.backgroundColor = color
    }
}

// MARK: - Window appearance

extension View {
    /// Makes the whole window light, dark, or follow the device (`.unspecified`), with a fade of everything on
    /// screen from the old look to the new when it changes. Done on the window rather than with `preferredColorScheme`, which also takes over the
    /// status bar's style: `toolbarColorScheme(_:for:)` keeps the status bar white this way.
    func windowAppearance(_ style: UIUserInterfaceStyle, fadeDuration: TimeInterval) -> some View {
        background(WindowAppearanceView(style: style, fadeDuration: fadeDuration))
    }
}

private struct WindowAppearanceView: UIViewRepresentable {
    let style: UIUserInterfaceStyle
    let fadeDuration: TimeInterval

    func makeUIView(context: Context) -> WindowAppearanceUIView {
        let view = WindowAppearanceUIView()
        view.style = style
        view.fadeDuration = fadeDuration
        return view
    }

    func updateUIView(_ uiView: WindowAppearanceUIView, context: Context) {
        uiView.fadeDuration = fadeDuration
        uiView.change(to: style)
    }
}

private final class WindowAppearanceUIView: UIView {
    var style: UIUserInterfaceStyle = .unspecified
    var fadeDuration: TimeInterval = 0.3

    /// Not drawn, and doesn't catch touches: it is only there to reach the window.
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// The first time it reaches a window, the appearance is set as it is, with no fade.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        window?.overrideUserInterfaceStyle = style
    }

    /// How long to wait, under the picture of the old look, for the new one to be drawn everywhere. The views that are
    /// drawn by a shader or in layers of their own take a frame or two longer than the rest to follow the change.
    private let settleDuration: Duration = .milliseconds(100)

    /// Changes the window's appearance behind a picture of how it looked, and fades the picture away once the new
    /// look is drawn. Fading between the two looks directly shows some views still in the old colours, which then jump.
    func change(to newStyle: UIUserInterfaceStyle) {
        style = newStyle
        guard let window, window.overrideUserInterfaceStyle != newStyle else { return }
        let picture = window.snapshotView(afterScreenUpdates: false)
        if let picture {
            picture.frame = window.bounds
            picture.isUserInteractionEnabled = false
            window.addSubview(picture)
        }
        window.overrideUserInterfaceStyle = newStyle
        guard let picture else { return }
        // After the update that asked for it, not in the middle of it.
        Task { @MainActor [fadeDuration, settleDuration] in
            try? await Task.sleep(for: settleDuration)
            UIView.animate(withDuration: fadeDuration, delay: 0, options: .allowUserInteraction) {
                picture.alpha = 0
            } completion: { _ in
                picture.removeFromSuperview()
            }
        }
    }
}

// MARK: - Status bar

extension View {
    /// Keeps the status bar's content (clock, signal) white, for a screen that is dark at the top whatever the device's
    /// appearance. `for: .statusBar` is iOS 27 and later; before it the navigation bar's colour scheme sets the status bar's.
    @ViewBuilder
    func lightStatusBarContent() -> some View {
        if #available(iOS 27, *) {
            toolbarColorScheme(.dark, for: .statusBar)
        } else {
            toolbarColorScheme(.dark, for: .navigationBar)
        }
    }
}

// MARK: - Locale

extension Locale {
    /// The locale amounts are written in. Created once, since views format on every update.
    nonisolated static let enUS = Locale(identifier: "en_US")
}

// MARK: - Money

extension Decimal {
    /// A bitcoin amount with a fixed number of decimals, e.g. "≈0.000012 BTC".
    func formattedBTC(decimals: Int) -> String {
        "≈\(formatted(.number.locale(.enUS).precision(.fractionLength(decimals)))) BTC"
    }
}

extension Wallet {
    /// The BTC balance with six decimals, e.g. "≈0.000012 BTC".
    var formattedBTC: String {
        "≈\(balanceBTC.formatted(.number.precision(.fractionLength(6)))) BTC"
    }
}

extension String {
    /// The start and end with dots between, for an address or an id where all of it won't fit: "bc1q...hzp6" for
    /// 4 and 4. The dots separate the digits, so it is easier to check against the full one. Left as it is when the
    /// dots wouldn't make it shorter.
    func abbreviated(prefix: Int, suffix: Int) -> String {
        let dots = "..."
        guard count > prefix + suffix + dots.count else { return self }
        return "\(self.prefix(prefix))\(dots)\(self.suffix(suffix))"
    }
}

// MARK: - Color

extension Color {
    /// A colour from a hex value written as `0xRRGGBB`, e.g. `Color(hex: 0x73FFC0)`.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

// MARK: - Amounts

extension ColorScheme {
    /// How strong the digits of a big amount are (the balance, the amount being sent). In light mode they are solid and
    /// the currency symbol is softer; in dark mode the whole amount is soft, so it doesn't glare against the dark background.
    var amountDigitsOpacity: Double { self == .dark ? 0.9 : 1 }
    var amountSymbolOpacity: Double { self == .dark ? 0.5 : 0.6 }
}

extension UIApplication {
    /// Takes the keyboard down, whatever field has it.
    func dismissKeyboard() {
        sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    /// Opens the iOS share sheet with `items`, over whatever is on top (a sheet included), for Messages, WhatsApp and so on.
    func presentShareSheet(items: [Any]) {
        let scenes = connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow),
              var presenter = window.rootViewController
        else { return }
        while let presented = presenter.presentedViewController { presenter = presented }

        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        // Where it points from, if it is ever shown as a popover (iPad).
        controller.popoverPresentationController?.sourceView = presenter.view
        controller.popoverPresentationController?.sourceRect = CGRect(
            x: presenter.view.bounds.midX,
            y: presenter.view.bounds.maxY,
            width: 0,
            height: 0
        )
        presenter.present(controller, animated: true)
    }
}
