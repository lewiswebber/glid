//
//  StepHeading.swift
//  Glid
//

import SwiftUI

/// A step's title and the paragraph under it, under the `StepHeader`.
struct StepHeading: View {
    let title: LocalizedStringKey
    /// The paragraph under the title. Some steps have none.
    let message: LocalizedStringKey?
    /// A word or name set in semibold after the title, such as the wallet's name.
    var emphasis: String?
    /// Shows the message as an error.
    var isError = false
    /// Keeps room for this many lines of the message, so what is laid out around it doesn't move when it changes.
    var reservedMessageLines: Int?
    @ScaledMetric(relativeTo: .footnote) private var emphasisSize = UISettings.fontSmall
    @Environment(\.isShortScreen) private var isShort

    private var titleText: Text {
        guard let emphasis else { return Text(title) }
        let font = AppUIFont.swiftUIFont(size: emphasisSize, weight: .semibold)
        return Text("\(Text(title)) \(Text(emphasis).font(font))")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: UISettings.spacingMedium) {
            titleText
                .appFont(.small)
                .textCase(.uppercase)
                .stepText()
                // Wraps to a second line at larger text sizes, as the paragraph does, rather than ending in dots.
                .fixedSize(horizontal: false, vertical: true)
            if let message {
                Text(message)
                    .appFont(.small)
                    .tracking(UISettings.fontSmall * StepLayout.paragraphTracking)
                    .lineLimit(reservedMessageLines ?? .max, reservesSpace: reservedMessageLines != nil)
                    .stepText(0.5, isError: isError)
                    // The one text here that wraps: it takes the width it is given from the start.
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Never cut short when the screen is squeezed: the room goes from the gaps instead.
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        // The heading is placed once and moves as one with its step. Its text laid out again as the page comes in (the
        // paragraph wrapping) would otherwise animate from where it was first placed, sideways, against the rest.
        .geometryGroup()
        .padding(.top, StepLayout.headingGap(isShort: isShort))
    }
}
