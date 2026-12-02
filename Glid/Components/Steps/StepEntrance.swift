//
//  StepEntrance.swift
//  Glid
//

import SwiftUI

/// How a step is coming in, which decides how its content, buttons and keys animate.
enum StepEntrance {
    /// Not animated by the step: it comes in with its parent (Get Started blurring into the first step).
    case none
    /// To the next step: the content comes in from the right.
    case forward
    /// Back to the one before: the content comes in from the left.
    case back
    /// Up from the bottom, like a notification: a screen that replaces another within its step.
    case rise
}

extension EnvironmentValues {
    /// How the step on show came in. See `stepFlow(entrance:)`.
    @Entry var stepEntrance = StepEntrance.none
    /// The width of the screen the steps are in, which the content's distance to travel is a fraction of.
    @Entry var stepFlowWidth: CGFloat = 0
}

extension View {
    /// The step's content (headings, text, fields) and buttons: they come in from the side, blurred and invisible, and
    /// settle into place. The step before is gone at once.
    func stepContent() -> some View {
        modifier(StepContentEffect())
    }

    /// Makes this the step flow: gives the steps in it how they came in, and the width their distance to travel is a
    /// fraction of, which it measures itself, and the colour of their text (see `stepForeground`).
    func stepFlow(entrance: StepEntrance, foreground: Color = .white) -> some View {
        modifier(StepFlowModifier(entrance: entrance, foreground: foreground))
    }
}

private struct StepFlowModifier: ViewModifier {
    let entrance: StepEntrance
    let foreground: Color
    @State private var width: CGFloat = 0
    @Environment(\.self) private var environment

    /// Whether the flow's text is dark, which is what makes its icons bold (see `AppIcon`).
    private var foregroundIsDark: Bool {
        let color = foreground.resolve(in: environment)
        return 0.2126 * color.red + 0.7152 * color.green + 0.0722 * color.blue < 0.5
    }

    func body(content: Content) -> some View {
        content
            // A step is one screen with its field and buttons in view, which larger text sizes push off it (with the keyboard up, the name
            // step's Continue went under it at `.xxxLarge`), so the text grows with the setting only as far as the screen still holds it.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .foregroundStyle(foreground)
            .environment(\.stepForeground, foreground)
            .environment(\.iconsAreDark, foregroundIsDark)
            .environment(\.stepEntrance, entrance)
            .environment(\.stepFlowWidth, width)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

private struct StepContentEffect: ViewModifier {
    @Environment(\.stepEntrance) private var entrance
    @Environment(\.stepFlowWidth) private var width
    @State private var hasEntered = false

    private var isHidden: Bool { entrance != .none && !hasEntered }

    func body(content: Content) -> some View {
        let side = entrance == .back ? -1.0 : 1.0
        let distance = width * (entrance == .rise ? StepTiming.riseOffset : StepTiming.contentOffset)
        content
            .offset(
                x: isHidden && entrance != .rise ? side * distance : 0,
                y: isHidden && entrance == .rise ? distance : 0
            )
            .blur(radius: isHidden ? StepTiming.contentBlur : 0)
            .opacity(isHidden ? 0 : 1)
            // The first frame is drawn hidden, and this brings it in.
            .onAppear {
                withAnimation(entrance == .none ? nil : StepTiming.step) { hasEntered = true }
            }
    }
}
