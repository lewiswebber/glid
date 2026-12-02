//
//  StepHeader+Onboarding.swift
//  Glid
//

import SwiftUI

extension StepHeader {
    /// The header of a wallet creation step, with the step's place on the path.
    init(
        step: OnboardingStep,
        plan: OnboardingPlan,
        onBack: @escaping () -> Void,
        horizontalInset: CGFloat = StepLayout.contentInset,
        topPadding: CGFloat = UISettings.spacingXL,
        showsBack: Bool = true
    ) {
        self.init(
            number: plan.number(of: step),
            count: plan.count,
            onBack: onBack,
            horizontalInset: horizontalInset,
            topPadding: topPadding,
            showsBack: showsBack
        )
    }
}
