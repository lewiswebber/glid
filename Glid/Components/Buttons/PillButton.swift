//
//  PillButton.swift
//  Glid
//
//  Created by Lewis Webber on 25/10/2026.
//

import SwiftUI

/// The height presets a `PillButton` can use. Values come from `UISettings`.
enum PillSize {
    case small
    case medium
    case large
    case xl

    /// The size of a keypad's keys: large, and medium on a short screen.
    static func keypadKey(isShort: Bool) -> PillSize {
        isShort ? .medium : .large
    }

    var height: CGFloat {
        switch self {
        case .small: UISettings.sizeSmall
        case .medium: UISettings.sizeMedium
        case .large: UISettings.sizeLarge
        case .xl: UISettings.sizeXL
        }
    }
}

/// A capsule button. With a title it stretches to fill the available width (like Send / Receive);
/// without one it is a circle (like Scan / Stats).
///
///     PillButton("Send", icon: .send) { … }
///     PillButton(icon: .scan, accessibilityLabel: "Scan", style: .black) { … }
///     PillButton(icon: .stats, accessibilityLabel: "Stats", size: .large) { … }
struct PillButton: View {
    private let title: LocalizedStringKey?
    private let icon: PillIcon?
    /// Whether the icon sits after the title instead of before it.
    private let iconIsTrailing: Bool
    /// The button's own content, in place of the icon and title.
    private var content: AnyView?
    private let label: LocalizedStringKey
    private let style: GlassStyle
    private let size: PillSize
    private let action: () -> Void
    /// Tells titles apart, so a changed title swaps with a blur instead of cutting.
    private let titleID: String
    /// The largest text size a pill's title grows to, and the `TextButton` under it with it, so the two stay the same size.
    static let largestTitleSize = DynamicTypeSize.xxxLarge
    /// A fixed width in place of the usual fill / circle. Animates when it changes.
    private var widthOverride: CGFloat?
    /// Whether the title shows. Hiding it blurs it away and leaves the icon centred.
    private var showsTitle = true

    /// A button with an icon and a title. `style` sets its glass; the default is tinted by the wallet theme.
    init(
        _ title: LocalizedStringKey,
        icon: PillIcon,
        iconIsTrailing: Bool = false,
        style: GlassStyle = .automaticTint,
        size: PillSize = .xl,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.icon = icon
        self.iconIsTrailing = iconIsTrailing
        self.label = title
        self.titleID = String(describing: title)
        self.style = style
        self.size = size
        self.action = action
    }

    /// A button with just a title.
    init(
        _ title: LocalizedStringKey,
        style: GlassStyle = .automaticTint,
        size: PillSize = .xl,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.icon = nil
        self.iconIsTrailing = false
        self.label = title
        self.titleID = String(describing: title)
        self.style = style
        self.size = size
        self.action = action
    }

    /// A button with content of its own, e.g. a colour circle, a name and a dropdown icon. It stretches to fill the
    /// available width, like a titled one.
    init<Content: View>(
        accessibilityLabel: LocalizedStringKey,
        style: GlassStyle = .automaticTint,
        size: PillSize = .xl,
        action: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.title = nil
        self.icon = nil
        self.iconIsTrailing = false
        self.content = AnyView(content())
        self.label = accessibilityLabel
        self.titleID = ""
        self.style = style
        self.size = size
        self.action = action
    }

    /// An icon-only circular button.
    init(
        icon: PillIcon,
        accessibilityLabel: LocalizedStringKey,
        style: GlassStyle = .automaticTint,
        size: PillSize = .xl,
        action: @escaping () -> Void
    ) {
        self.title = nil
        self.icon = icon
        self.iconIsTrailing = false
        self.label = accessibilityLabel
        self.titleID = ""
        self.style = style
        self.size = size
        self.action = action
    }

    /// The same button at a fixed width, optionally with its title hidden. Change them inside an animation to
    /// morph between the two, e.g. a wide titled pill into a circle with just its icon.
    func sized(width: CGFloat?, showsTitle: Bool = true) -> PillButton {
        var button = self
        button.widthOverride = width
        button.showsTitle = showsTitle
        return button
    }

    var body: some View {
        Button(action: action) {
            // The icon and title fade out in the skeleton view, leaving the button's shape.
            Group {
                if let content {
                    content
                } else if let title {
                    HStack(spacing: UISettings.spacingMedium) {
                        if let icon, !iconIsTrailing {
                            icon
                        }
                        if showsTitle {
                            // A changed title swaps with a blur; a hidden one blurs away.
                            ZStack {
                                Text(title)
                                    .appFont(.small)
                                    .textCase(.uppercase)
                                    // The pill has one height, so its title grows with the text size only as far as it fits.
                                    .dynamicTypeSize(...Self.largestTitleSize)
                                    .fixedSize()
                                    .id(titleID)
                                    .transition(.blurReplace)
                            }
                            .transition(.blurReplace)
                        }
                        if let icon, iconIsTrailing {
                            // The icon goes to the far end of the button, with room before the edge.
                            Spacer(minLength: 0)
                            icon
                        }
                    }
                    .padding(.horizontal, iconIsTrailing ? UISettings.spacingXL : 0)
                } else if let icon {
                    icon
                }
            }
            .fadesInSkeleton()
        }
        .buttonStyle(PillButtonStyle(
            style: style,
            hasTitle: title != nil || content != nil,
            height: size.height,
            width: widthOverride
        ))
        .accessibilityLabel(label)
    }
}

private struct PillButtonStyle: ButtonStyle {
    let style: GlassStyle
    let hasTitle: Bool
    let height: CGFloat
    let width: CGFloat?

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            // Black on light glass, white on dark glass.
            .glassColorScheme(style)
            .foregroundStyle(Color.primary)
            .lineLimit(1)
            .frame(maxWidth: hasTitle && width == nil ? .infinity : nil)
            .frame(width: width ?? (hasTitle ? nil : height), height: height)
            .clipShape(Capsule())
            .background { GlassBackground(shape: Capsule(), style: style) }
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

// MARK: - Icons

/// The button icons. Most come from the `Icons` folder in the asset catalog (exported from Figma as 24pt SVGs), as
/// template images so they follow the button's foreground colour. The appearance picker's icons are drawn in code, as
/// the set has none, and the Apple logo and the cloud are SF Symbols.
enum PillIcon: View {
    case send
    case minus
    case plus
    case stats
    case scan
    case close
    case back
    case next
    case dropdown
    case copy
    case paste
    case share
    /// An arrow out, for opening something outside the app.
    case external
    /// The appearance picker's icons: a circle half filled for following the device, a sun, and a moon.
    case appearanceSystem
    case sun
    case moon
    /// The Apple logo, for anything that goes through iCloud or the Apple ID.
    case apple
    /// A cloud, for what is kept in iCloud.
    case icloud
    /// Face ID and Touch ID, for the phone's own ways of recognising the person.
    case faceID
    case touchID
    /// A padlock, for what is kept safe.
    case lock
    /// A QR code, for an address that is shared.
    case qrCode
    /// A triangle with an exclamation mark, for a warning.
    case warning

    var body: some View {
        switch self {
        case .warning:
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: UISettings.fontMedium))
                .frame(width: UISettings.sizeSmall, height: UISettings.sizeSmall)
                .accessibilityHidden(true)

        case .qrCode:
            Image(systemName: "qrcode")
                .font(.system(size: UISettings.fontMedium))
                .frame(width: UISettings.sizeSmall, height: UISettings.sizeSmall)
                .accessibilityHidden(true)

        case .apple:
            Image(systemName: "apple.logo")
                .font(.system(size: UISettings.fontMedium))
                .frame(width: UISettings.sizeSmall, height: UISettings.sizeSmall)
                .accessibilityHidden(true)

        case .icloud:
            Image(systemName: "icloud")
                .font(.system(size: UISettings.fontMedium))
                .frame(width: UISettings.sizeSmall, height: UISettings.sizeSmall)
                .accessibilityHidden(true)

        case .faceID:
            Image(systemName: "faceid")
                .font(.system(size: UISettings.fontMedium))
                .frame(width: UISettings.sizeSmall, height: UISettings.sizeSmall)
                .accessibilityHidden(true)

        case .touchID:
            Image(systemName: "touchid")
                .font(.system(size: UISettings.fontMedium))
                .frame(width: UISettings.sizeSmall, height: UISettings.sizeSmall)
                .accessibilityHidden(true)

        case .lock:
            Image(systemName: "lock")
                .font(.system(size: UISettings.fontMedium))
                .frame(width: UISettings.sizeSmall, height: UISettings.sizeSmall)
                .accessibilityHidden(true)

        case .close:
            // Use `CloseButton`, which is the one close button.
            asset("cross")

        case .back:
            asset("arrow_left")

        case .next:
            asset("arrow_right")

        case .appearanceSystem:
            // A circle with its right half filled.
            Circle()
                .stroke(lineWidth: 1)
                .frame(width: 16, height: 16)
                .overlay {
                    Circle()
                        .frame(width: 16, height: 16)
                        .mask(alignment: .trailing) { Rectangle().frame(width: 8, height: 16) }
                }
                .frame(width: UISettings.sizeSmall, height: UISettings.sizeSmall)
                .accessibilityHidden(true)

        case .sun:
            // A small circle with eight short rays round it.
            Path { sun in
                sun.addEllipse(in: CGRect(x: 8, y: 8, width: 8, height: 8))
                for ray in 0..<8 {
                    let angle = Double(ray) * .pi / 4
                    let direction = CGPoint(x: cos(angle), y: sin(angle))
                    sun.move(to: CGPoint(x: 12 + 6.5 * direction.x, y: 12 + 6.5 * direction.y))
                    sun.addLine(to: CGPoint(x: 12 + 9 * direction.x, y: 12 + 9 * direction.y))
                }
            }
            .stroke(lineWidth: 1)
            .frame(width: UISettings.sizeSmall, height: UISettings.sizeSmall)
            .accessibilityHidden(true)

        case .moon:
            // A crescent: the outside of a circle (middle 12, 12, radius 8) with a bite taken out by a second, smaller
            // one (middle 15.5, 9, radius 6.5). The arcs run between the two circles' meeting points, in degrees on
            // each circle.
            Path { moon in
                func point(_ middle: CGPoint, _ radius: Double, _ degrees: Double) -> CGPoint {
                    let angle = degrees * .pi / 180
                    return CGPoint(x: middle.x + radius * cos(angle), y: middle.y + radius * sin(angle))
                }
                let outer = CGPoint(x: 12, y: 12)
                let bite = CGPoint(x: 15.5, y: 9)
                moon.move(to: point(outer, 8, 265))
                for degrees in stride(from: 265.0, through: 14, by: -3) {
                    moon.addLine(to: point(outer, 8, degrees))
                }
                moon.addLine(to: point(outer, 8, 14))
                for degrees in stride(from: 49.0, through: 230, by: 3) {
                    moon.addLine(to: point(bite, 6.5, degrees))
                }
                moon.closeSubpath()
            }
            .stroke(style: StrokeStyle(lineWidth: 1, lineJoin: .round))
            .frame(width: UISettings.sizeSmall, height: UISettings.sizeSmall)
            .accessibilityHidden(true)

        case .dropdown:
            asset("chevron_down")

        case .copy:
            asset("copy")

        case .paste:
            asset("paste")

        case .share:
            asset("share")

        case .external:
            asset("arrow_ne")

        case .send, .minus:
            asset("minus")

        case .plus:
            asset("plus")

        case .stats:
            asset("chart")

        case .scan:
            asset("scan")
        }
    }
    /// An icon from the asset catalog's `Icons` folder, in a square the size of the other icons.
    private func asset(_ name: String) -> some View {
        AppIcon(name)
            .accessibilityHidden(true)
    }
}
