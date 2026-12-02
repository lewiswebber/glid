//
//  OnboardingHeadline.swift
//  Glid
//

import SwiftUI

/// The big light headline of the wallet creation screens, as on the recovery phrase intro.
struct OnboardingHeadline: View {
    private let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) {
        self.text = text
    }

    var body: some View {
        // Display text stops growing at the default size (see `appFont`), and its line height has to stop with it: so the line height
        // is measured inside the same limit.
        HeadlineText(text: text)
            .dynamicTypeSize(...DynamicTypeSize.large)
    }
}

private struct HeadlineText: View {
    let text: LocalizedStringKey

    /// The size and line height from the design, in between the type scale's large (24) and xl (64).
    private let size: CGFloat = 42
    @ScaledMetric(relativeTo: .largeTitle) private var lineHeight: CGFloat = 44
    /// The tightening, as a fraction of the size.
    private let tracking = -0.06

    var body: some View {
        Text(text)
            .appFont(size: size, relativeTo: .largeTitle, weight: .light)
            .lineHeight(.exact(points: lineHeight))
            .tracking(size * tracking)
            .stepText()
    }
}
