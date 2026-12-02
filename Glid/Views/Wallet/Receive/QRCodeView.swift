//
//  QRCodeView.swift
//  Glid
//
//  Created by Lewis Webber on 28/10/2026.
//

import CoreImage.CIFilterBuiltins
import SwiftUI

/// A QR code of some text, in the current foreground colour on a clear background. The modules are drawn rounded,
/// where they don't touch another, so the code reads as soft blobs rather than a grid of squares.
struct QRCodeView: View {
    let text: String
    @State private var modules: QRModules?

    var body: some View {
        Group {
            if let modules {
                QRModulesShape(modules: modules)
                    .fill(.foreground)
            } else {
                Color.clear
            }
        }
        .task(id: text) { modules = QRModules(text: text) }
        .accessibilityLabel("QR code")
    }
}

/// Which squares of a QR code are dark, row by row from the top.
private struct QRModules {
    let size: Int
    private let dark: [Bool]

    /// The modules of a code for `text`, or nil when there is no text or the code can't be made.
    init?(text: String) {
        guard !text.isEmpty else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        // The output is one pixel per module.
        guard let output = filter.outputImage,
              let cgImage = CIContext().createCGImage(output, from: output.extent)
        else { return nil }

        let size = cgImage.width
        var pixels = [UInt8](repeating: 255, count: size * cgImage.height)
        let didDraw = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: size,
                height: cgImage.height,
                bitsPerComponent: 8,
                bytesPerRow: size,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: cgImage.height))
            return true
        }
        guard didDraw, cgImage.height == size else { return nil }

        self.size = size
        self.dark = pixels.map { $0 < 128 }
    }

    /// Whether the module at `column`, `row` is dark. Outside the code is light.
    func isDark(_ column: Int, _ row: Int) -> Bool {
        guard (0..<size).contains(column), (0..<size).contains(row) else { return false }
        return dark[row * size + column]
    }
}

/// The dark modules as one outline. Each is a square whose corners are rounded when neither of the neighbours
/// beside that corner is dark, so touching modules join up and only the outer corners of a blob are soft.
private struct QRModulesShape: Shape {
    let modules: QRModules

    /// How round a free corner is, as a share of a module: 0.5 turns a lone module into a circle.
    private let roundness: CGFloat = 0.5

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let cell = side / CGFloat(modules.size)
        let radius = cell * roundness
        // Centred, in case the rect isn't square.
        let origin = CGPoint(x: rect.midX - side / 2, y: rect.midY - side / 2)

        var path = Path()
        for row in 0..<modules.size {
            for column in 0..<modules.size where modules.isDark(column, row) {
                let hasUp = modules.isDark(column, row - 1)
                let hasDown = modules.isDark(column, row + 1)
                let hasLeft = modules.isDark(column - 1, row)
                let hasRight = modules.isDark(column + 1, row)
                let shape = UnevenRoundedRectangle(
                    topLeadingRadius: hasUp || hasLeft ? 0 : radius,
                    bottomLeadingRadius: hasDown || hasLeft ? 0 : radius,
                    bottomTrailingRadius: hasDown || hasRight ? 0 : radius,
                    topTrailingRadius: hasUp || hasRight ? 0 : radius
                )
                let square = CGRect(
                    x: origin.x + CGFloat(column) * cell,
                    y: origin.y + CGFloat(row) * cell,
                    width: cell,
                    height: cell
                )
                path.addPath(shape.path(in: square))
            }
        }
        return path
    }
}

extension Collection {
    /// The elements in consecutive pieces of `size`; the last may be shorter.
    func chunked(by size: Int) -> [[Element]] {
        var result: [[Element]] = []
        var start = startIndex
        while start != endIndex {
            let end = index(start, offsetBy: size, limitedBy: endIndex) ?? endIndex
            result.append(Array(self[start..<end]))
            start = end
        }
        return result
    }
}
