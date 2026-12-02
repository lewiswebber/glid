//
//  OnboardingChoiceView.swift
//  Glid
//

import SwiftUI

/// A screen with a big headline and a paragraph, and the main action as a pill at the bottom. Usually it puts a choice
/// to the person, the other choice being plain text under the pill (the backup choice and the import choice); without
/// a secondary choice it is just the pill (the recovery phrase's introduction).
struct OnboardingChoiceView: View {
    let headline: LocalizedStringKey
    let message: LocalizedStringKey
    let primaryTitle: LocalizedStringKey
    var primaryIcon: PillIcon?
    let onPrimary: () -> Void
    var secondaryTitle: LocalizedStringKey?
    var onSecondary: () -> Void = {}

    @Environment(\.isShortScreen) private var isShort

    /// The gap between the progress header and the headline, and between the headline and the paragraph.
    private var titleTopGap: CGFloat { isShort ? UISettings.spacingLarge : UISettings.spacingXL + UISettings.spacingLarge }
    private var paragraphGap: CGFloat { isShort ? UISettings.spacingLarge : UISettings.sizeXL / 2 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                OnboardingHeadline(headline)
                    // The full width it is given, like the paragraph: a box that hugs its lines resizes if the wrap changes
                    // as the screen comes in, and the words slide to their new line.
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    // A little narrower than the screen, so the headline wraps as in the design.
                    .padding(.trailing, UISettings.spacingLarge)
                    .padding(.top, titleTopGap)

                Text(message)
                    .appFont(.small)
                    .tracking(UISettings.fontSmall * StepLayout.paragraphTracking)
                    .stepText()
                    // Takes the width it is given from the start, so its lines are wrapped once and not again as the screen comes in.
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, paragraphGap)
            }
            // Placed once and moved as one with its step, like `StepHeading`: the wrapped text can't slide on its own.
            .geometryGroup()
            .stepContent()

            Spacer(minLength: 0)

            VStack(spacing: 0) {
                primaryButton
                    .stepContent()
                if let secondaryTitle {
                    TextButton(secondaryTitle, action: onSecondary)
                        .stepContent()
                }
            }
            .padding(.bottom, StepLayout.bottomInset(isShort: isShort))
        }
    }

    @ViewBuilder
    private var primaryButton: some View {
        if let primaryIcon {
            PillButton(primaryTitle, icon: primaryIcon, style: .black, size: .large, action: onPrimary)
        } else {
            PillButton(primaryTitle, style: .black, size: .large, action: onPrimary)
        }
    }
}
