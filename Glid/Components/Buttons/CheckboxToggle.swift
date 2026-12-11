//
//  CheckboxToggle.swift
//  Glid
//

import SwiftUI

/// A checkbox with a label, drawn with thin lines like the app's icons. Tapping anywhere on the row toggles it.
struct CheckboxToggle: View {
    private let title: LocalizedStringKey
    @Binding private var isOn: Bool

    init(_ title: LocalizedStringKey, isOn: Binding<Bool>) {
        self.title = title
        _isOn = isOn
    }

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(spacing: UISettings.spacingMedium) {
                CheckboxBox(isOn: isOn)
                Text(title)
                    .appFont(.small)
                    .multilineTextAlignment(.leading)
                    // Wraps onto the lines it needs at large text sizes, rather than being cut short.
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

/// The box of a checkbox, drawn with thin lines like the app's icons, with its check mark when `isOn`. In the colour of the flow's text.
struct CheckboxBox: View {
    let isOn: Bool
    @Environment(\.stepForeground) private var foreground

    var body: some View {
        Rectangle()
            .fill(foreground.opacity(isOn ? 0.15 : 0))
            .overlay { Rectangle().stroke(lineWidth: 1) }
            .overlay {
                // The check mark, on a 24pt grid like the icons.
                Path { check in
                    check.move(to: CGPoint(x: 6.5, y: 12.5))
                    check.addLine(to: CGPoint(x: 10.5, y: 16.5))
                    check.addLine(to: CGPoint(x: 17.5, y: 8))
                }
                .stroke(style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))
                .opacity(isOn ? 1 : 0)
            }
            .frame(width: UISettings.sizeSmall, height: UISettings.sizeSmall)
            .animation(.easeOut(duration: 0.15), value: isOn)
            .accessibilityHidden(true)
    }
}
