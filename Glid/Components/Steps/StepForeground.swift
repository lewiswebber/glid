//
//  StepForeground.swift
//  Glid
//

import SwiftUI

extension EnvironmentValues {
    /// The colour of the text and lines of a step flow, which depends on what it is on: white on the launch onboarding's
    /// gradient and the send flow's wallet background, the sheet's own text colour in the wallet manager. Set by
    /// `stepFlow(entrance:foreground:)`, which also makes it the flow's `.foregroundStyle`. Text uses `stepText`. What can't
    /// (a text field's placeholder and caret, a UIKit field, a drawing) reads this. A bare `.primary` in a placeholder comes out
    /// much fainter than the colour it is meant to be.
    @Entry var stepForeground = Color.white
}

extension View {
    /// The step flow's text colour (see `stepForeground`), at `opacity` of it, or red for an error. Everywhere a step shows
    /// text, so it reads on whatever the flow is on.
    func stepText(_ opacity: Double = 1, isError: Bool = false) -> some View {
        modifier(StepTextModifier(opacity: opacity, isError: isError))
    }
}

private struct StepTextModifier: ViewModifier {
    let opacity: Double
    let isError: Bool
    @Environment(\.stepForeground) private var foreground

    func body(content: Content) -> some View {
        content.foregroundStyle(isError ? Color.red : foreground.opacity(opacity))
    }
}
