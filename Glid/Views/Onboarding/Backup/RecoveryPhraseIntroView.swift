//
//  RecoveryPhraseIntroView.swift
//  Glid
//

import SwiftUI

/// Explains what a recovery phrase is before it is shown, so the person has pen and paper ready.
struct RecoveryPhraseIntroView: View {
    let onShow: () -> Void

    var body: some View {
        OnboardingChoiceView(
            headline: "Your recovery phrase",
            message: "These 12 words, in this order, are the key to your wallet. With them, you can get it back on any phone. Get a pen and paper ready to write them down.",
            primaryTitle: "Show my phrase",
            onPrimary: onShow
        )
    }
}
