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
            message: "A recovery phrase is a series of 12 words in a specific order. This word combination is unique to your wallet. Make sure to have pen and paper ready so you can write it down.",
            primaryTitle: "Show my phrase",
            onPrimary: onShow
        )
    }
}
