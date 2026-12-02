//
//  WalletManagerStepPage.swift
//  Glid
//

import SwiftUI

/// A page of the wallet manager made of a screen of the creation flow (the backup password, the recovery phrase), under a
/// header with the back arrow. The screens are laid out as they are in the flow, so the page gives them its insets and keeps
/// them clear of the bottom and the keyboard.
struct WalletManagerStepPage<Content: View>: View {
    let title: LocalizedStringResource?
    /// The space above the header.
    let topInset: CGFloat
    let bottomInset: CGFloat
    let bottomOverhang: CGFloat
    /// Nil leaves the back arrow out (see `WalletManagerPageHeader`).
    let onBack: (() -> Void)?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            WalletManagerPageHeader(title: title, onBack: onBack)
                .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: onBack == nil)
                .stepContent()

            content()
                .padding(.horizontal, WalletManagerLayout.inset)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.top, topInset)
        .keepsClearOfBottom(inset: bottomInset, overhang: bottomOverhang)
    }
}

extension View {
    /// Keeps a page of the wallet manager above the bottom of the screen, or above the keyboard while that is up.
    ///
    /// The sheet reaches `overhang` past the bottom of the screen, and the wallet screen ignores the safe area, keyboard
    /// included, so the page does this itself.
    func keepsClearOfBottom(inset: CGFloat, overhang: CGFloat) -> some View {
        modifier(KeepsClearOfBottomModifier(inset: inset, overhang: overhang))
    }
}

private struct KeepsClearOfBottomModifier: ViewModifier {
    let inset: CGFloat
    let overhang: CGFloat
    /// How far the keyboard rises from the bottom of the screen, or 0 while it is down.
    @State private var keyboardHeight: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .padding(.bottom, overhang + (keyboardHeight > 0 ? keyboardHeight : inset))
            .tracksKeyboard(height: $keyboardHeight)
    }
}
