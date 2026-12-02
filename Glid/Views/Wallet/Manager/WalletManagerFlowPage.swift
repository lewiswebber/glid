//
//  WalletManagerFlowPage.swift
//  Glid
//

import SwiftUI

/// A page of the wallet manager that is the wallet creation or import flow (`OnboardingView`, embedded), opened on its first
/// screen from the sheet that Add new wallet opens. It has its own pages inside, which slide like the manager's. The back
/// arrow on the first screen goes back to the wallet list.
struct WalletManagerFlowPage: View {
    let start: OnboardingStep
    /// The screen's bottom safe area and how far the sheet reaches past it: the flow sits above both, or above the keyboard
    /// while that is up (see `keepsClearOfBottom`).
    let bottomInset: CGFloat
    let bottomOverhang: CGFloat
    /// Set for as long as the page is up: a swipe down mustn't close the sheet and throw away what has been typed.
    @Binding var blocksSwipeDown: Bool
    let onFinish: () -> Void
    let onBack: () -> Void

    var body: some View {
        OnboardingView(
            isEmbedded: true,
            security: .alreadySetUp,
            startingAt: start,
            onFinish: finish,
            onClose: back
        )
        .keepsClearOfBottom(inset: bottomInset, overhang: bottomOverhang)
        .onAppear { blocksSwipeDown = true }
        .onDisappear { blocksSwipeDown = false }
        // The screens animate a lot, one after another, over a sheet that is itself a still picture.
        .holdsFrameRate(true)
    }

    private func back() {
        UIApplication.shared.dismissKeyboard()
        onBack()
    }

    private func finish() {
        UIApplication.shared.dismissKeyboard()
        onFinish()
    }
}
