//
//  ProgressLine.swift
//  Glid
//

import SwiftUI

/// A 1pt line with a faint track and, over it, the part that is done, in the step flow's colour. It is the progress line at the
/// top of every `StepHeader` and of `LoadingProgressView`. It has no animation of its own: whoever changes `fraction` decides.
struct ProgressLine: View {
    /// How much of the line is done, 0 to 1.
    let fraction: Double
    @Environment(\.stepForeground) private var foreground

    var body: some View {
        Rectangle()
            .fill(foreground.opacity(0.3))
            .frame(height: 1)
            .overlay(alignment: .leading) {
                GeometryReader { line in
                    Rectangle()
                        .fill(foreground)
                        .frame(width: line.size.width * min(max(fraction, 0), 1))
                }
            }
            .accessibilityHidden(true)
    }
}
