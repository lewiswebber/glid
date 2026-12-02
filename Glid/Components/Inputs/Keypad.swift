//
//  Keypad.swift
//  Glid
//

import SwiftUI

/// The number keypad of the PIN and amount screens: three rows of digits, then a key at the bottom left, 0, and Del. The keys scale
/// in one after another as the step comes in (see `StepEntrance`, and `KeypadTiming` for how).
struct Keypad: View {
    /// What the bottom left key types, like "." on the amount screen. Without one the place is left empty.
    var leadingKey: String?
    /// Whether Del has anything to delete. Without, it is dimmed and does nothing.
    let canDelete: Bool
    /// Turns every key off, as while a wrong PIN is shown.
    var isDisabled = false
    /// Whether the keypad is on a screen with nothing behind it (a gradient, or blurred already), so the keys need no blur
    /// of their own: they are a `FlatBackground` instead. In dark mode they also dim less when pressed.
    var isFlat = false
    /// Whether Del is a key like the others, instead of the black button the PIN screen has.
    var hasPlainDelete = false
    /// The scale the keys come in from. See `KeypadTiming`.
    var startScale = KeypadTiming.pinStartScale
    let onKey: (String) -> Void
    let onDelete: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isShortScreen) private var isShort

    /// The keys' height, less on a short screen so the keypad and what is above it fit.
    private var keySize: PillSize { PillSize.keypadKey(isShort: isShort) }

    private let rows = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"]]

    /// The keys scale in row by row: `index` is the key's place in that order.
    var body: some View {
        VStack(spacing: UISettings.spacingSmall) {
            ForEach(rows.indices, id: \.self) { row in
                HStack(spacing: UISettings.spacingSmall) {
                    ForEach(rows[row].indices, id: \.self) { column in
                        key(rows[row][column], index: row * rows[row].count + column)
                    }
                }
            }
            HStack(spacing: UISettings.spacingSmall) {
                if let leadingKey {
                    key(leadingKey, index: 9)
                } else {
                    // Keeps 0 under the middle column.
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: keySize.height)
                }
                key("0", index: 10)
                deleteKey
                    .disabled(!canDelete || isDisabled)
                    .opacity(canDelete ? 1 : 0.5)
            }
        }
    }

    @ViewBuilder
    private var deleteKey: some View {
        // The key says "Del" to fit; VoiceOver says the word.
        if hasPlainDelete {
            key("Del", index: 11, action: onDelete)
                .accessibilityLabel("Delete")
        } else {
            PillButton("Del", style: .black, size: keySize, action: onDelete)
                .stepKey(11, startScale: startScale)
                .accessibilityLabel("Delete")
        }
    }

    private func key(_ symbol: String, index: Int, action: (() -> Void)? = nil) -> some View {
        Button { if let action { action() } else { onKey(symbol) } } label: {
            Text(LocalizedStringKey(symbol))
                .appFont(.small)
        }
        .buttonStyle(KeypadKeyStyle(isFlat: isFlat, isDark: colorScheme == .dark, height: keySize.height))
        .disabled(isDisabled)
        .stepKey(index, startScale: startScale)
    }
}

/// A keypad key: glass that flashes bright when pressed and fades back slowly once let go, like the keys of the iOS
/// passcode screen.
private struct KeypadKeyStyle: ButtonStyle {
    /// A flat fill instead of glass.
    let isFlat: Bool
    let isDark: Bool
    let height: CGFloat

    /// How bright a flat key's flash is in dark mode.
    private let flatFlashOpacity = 0.3

    /// A flat key in dark mode flashes dimly, and keeps its white number.
    private var isDimFlash: Bool { isFlat && isDark }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            // Dark on the flash, whatever the colour scheme.
            .foregroundStyle(configuration.isPressed && !isDimFlash ? Color.black : Color.primary)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background {
                if isFlat {
                    FlatBackground(shape: Capsule())
                } else {
                    GlassBackground(shape: Capsule(), style: .automatic)
                }
            }
            .overlay {
                Capsule()
                    .fill(isDimFlash ? AnyShapeStyle(.white.opacity(flatFlashOpacity)) : AnyShapeStyle(Color.white.exposureAdjust(KeypadTiming.keyFlashExposure)))
                    .opacity(configuration.isPressed ? 1 : 0)
            }
            // The flash comes on at once and fades out.
            .animation(configuration.isPressed ? nil : .easeOut(duration: KeypadTiming.keyFlashFade), value: configuration.isPressed)
    }
}

/// Every number that tunes how the keypad moves, in one place. Times are in seconds.
enum KeypadTiming {
    /// The keys scaling and fading in one after another, `stagger` apart, starting `delay` after the step does.
    /// They start from `pinStartScale` on the PIN screens and `amountStartScale` on the send amount. A scale of
    /// exactly 0 can't be inverted, which Core Graphics complains about.
    static let response = 0.35
    static let delay = 0.02
    static let stagger = 0.02
    static let pinStartScale = 0.5
    static let amountStartScale = 0.8
    /// A pressed key's flash: how many stops brighter than white it goes, on displays that can show it (HDR), and how
    /// long it takes to fade once the key is let go.
    static let keyFlashExposure = 1.0
    static let keyFlashFade = 0.6

    static var animation: Animation { StepTiming.spring(response) }
}

extension View {
    /// A keypad key, which stays where it is and scales (from `startScale`) and fades in. `index` staggers it after the keys
    /// before it.
    func stepKey(_ index: Int, startScale: Double = KeypadTiming.pinStartScale) -> some View {
        modifier(StepKeyEffect(
            delay: KeypadTiming.delay + Double(index) * KeypadTiming.stagger,
            startScale: startScale
        ))
    }
}

private struct StepKeyEffect: ViewModifier {
    let delay: Double
    let startScale: Double
    @Environment(\.stepEntrance) private var entrance
    @State private var hasEntered = false

    private var isHidden: Bool { entrance != .none && !hasEntered }

    func body(content: Content) -> some View {
        content
            .scaleEffect(isHidden ? startScale : 1)
            .opacity(isHidden ? 0 : 1)
            .allowsHitTesting(!isHidden)
            .onAppear {
                withAnimation(entrance == .none ? nil : KeypadTiming.animation.delay(delay)) { hasEntered = true }
            }
    }
}
