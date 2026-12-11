//
//  StepHeader.swift
//  Glid
//

import SwiftUI

/// The top of every numbered step: a progress line, the back arrow and the step's number, and optionally a title in the
/// middle. It stays put as the steps slide, and the line grows to the new step.
struct StepHeader: View {
    /// The step's place, and how many steps there are.
    let number: Int
    let count: Int
    let onBack: () -> Void
    /// The content's inset from the edge, and the space above the line. The defaults are the full-screen flows'; the flow in
    /// the wallet manager's sheet sets them to line up with the manager's other pages.
    var horizontalInset = StepLayout.contentInset
    var topPadding = UISettings.spacingXL
    /// Whether the back arrow shows. Hidden, it still keeps its place, so the header doesn't change height.
    var showsBack = true
    /// What is in the middle of the header, between the arrow and the number. It changes with a fade.
    var title: StepTitle?
    /// A line in the tiny font, styled like the title, right under it, which takes no room of its own. It fades when it changes.
    var detail: StepTitle?
    @Environment(\.stepForeground) private var foreground
    /// How wide the back arrow and the step number are, which the title keeps clear of (it is cut off with dots rather than run under them).
    @State private var leadingWidth: CGFloat = 0
    @State private var trailingWidth: CGFloat = 0

    init(
        number: Int,
        count: Int,
        onBack: @escaping () -> Void,
        horizontalInset: CGFloat = StepLayout.contentInset,
        topPadding: CGFloat = UISettings.spacingXL,
        showsBack: Bool = true,
        title: StepTitle? = nil,
        detail: StepTitle? = nil
    ) {
        self.number = number
        self.count = count
        self.onBack = onBack
        self.horizontalInset = horizontalInset
        self.topPadding = topPadding
        self.showsBack = showsBack
        self.title = title
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: UISettings.spacingMedium) {
            // A faint track with the steps done so far drawn over it.
            ProgressLine(fraction: Double(number) / Double(count))

            HStack {
                BackButton(action: onBack)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { leadingWidth = $0 }
                    .opacity(showsBack ? 1 : 0)
                    .allowsHitTesting(showsBack)
                    .accessibilityHidden(!showsBack)

                Spacer()

                Text(String(format: "%02d / %02d", number, count))
                    .appFont(.small)
                    .contentTransition(.numericText(value: Double(number)))
                    .accessibilityLabel("Step \(number) of \(count)")
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { trailingWidth = $0 }
            }
            .foregroundStyle(foreground)
            // In the middle of the screen, whatever the arrow and the number take at either side, and no wider than what both leave free.
            .overlay {
                FadingContent(value: title, key: title) { title in
                    (title?.text ?? Text(" "))
                        .appFont(.small)
                        // It sits in the middle between the arrow and the number, which grow with the text size and meet it if it grows too.
                        .dynamicTypeSize(...DynamicTypeSize.large)
                        .lineLimit(1)
                        .opacity(title == nil ? 0 : 0.7)
                        .accessibilityHidden(title == nil)
                }
                .overlay(alignment: .bottom) { detailLine }
                .padding(.horizontal, max(leadingWidth, trailingWidth) + UISettings.spacingSmall)
            }
        }
        .padding(.horizontal, horizontalInset)
        .padding(.top, topPadding)
    }

    /// The detail, hung from the title's bottom edge (its top is aligned to it), so the title stays where it is.
    private var detailLine: some View {
        FadingContent(value: detail, key: detail) { detail in
            (detail?.text ?? Text(" "))
                .appFont(.tiny)
                .dynamicTypeSize(...DynamicTypeSize.large)
                .lineLimit(1)
                .fixedSize()
                .opacity(detail == nil ? 0 : 0.7)
                .accessibilityHidden(detail == nil)
        }
        .alignmentGuide(.bottom) { $0[.top] }
    }
}

/// A header's title: a value, with an optional prefix in a fainter style ("TO: "). It is `Equatable` so `StepHeader` can
/// fade it when it changes.
struct StepTitle: Equatable {
    var prefix = ""
    var value: String
    /// How strong the value is, on top of the title's own opacity.
    var valueOpacity = 1.0

    fileprivate var text: Text {
        let prefixText = Text(prefix).foregroundStyle(.primary.opacity(0.5))
        let valueText = Text(value).foregroundStyle(.primary.opacity(valueOpacity))
        return Text("\(prefixText)\(valueText)")
    }
}
