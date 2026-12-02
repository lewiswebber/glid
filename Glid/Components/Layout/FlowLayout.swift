//
//  FlowLayout.swift
//  Glid
//

import SwiftUI

/// Lays its views out in rows, left to right, starting a new row when the next view doesn't fit. Each view keeps its own
/// width, so a row of pills is as many as fit.
struct FlowLayout: Layout {
    let spacing: CGFloat

    /// How much a view may go past the end of a row and still count as fitting. The layout is placed at the width of its
    /// widest row, and adding up the same widths again can come out a hair over it: without this the last view of that
    /// row would drop onto a row of its own, below the room the layout asked for.
    private let tolerance: CGFloat = 0.01

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(in: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let arrangement = arrange(in: bounds.width, subviews: subviews)
        for (subview, position) in zip(subviews, arrangement.positions) {
            subview.place(at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y), proposal: .unspecified)
        }
    }

    private func arrange(in width: CGFloat, subviews: Subviews) -> (positions: [CGPoint], size: CGSize) {
        var positions: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            // A new row, unless this is the first view on it.
            if x > 0 && x + size.width > width + tolerance {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            positions.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return (positions, CGSize(width: widest, height: y + rowHeight))
    }
}
