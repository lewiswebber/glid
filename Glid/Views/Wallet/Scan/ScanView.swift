//
//  ScanView.swift
//  Glid
//
//  Created by Lewis Webber on 26/10/2026.
//

import SwiftUI
import AVFoundation

/// The full-screen QR scanner the scan button opens into: black, with the back camera filling the screen.
struct ScanView: View {
    @Environment(\.dismiss) private var dismiss
    /// Called with the address in each QR code the camera reads that holds one (a payment link's prefix and query are removed). A
    /// code that isn't an address only shows a toast, and the camera keeps looking. The scanner doesn't close itself: the
    /// caller decides.
    var onAddress: ((String) -> Void)?
    @State private var scannedCode: String?
    @State private var isCameraDenied = false
    /// False while the scanner is still growing out of its button: just black and the close button until then.
    /// The camera, and the permission question the first time, wait for it, so the question doesn't interrupt the zoom.
    /// Only the first time: once the question has been answered there is nothing to interrupt it, so it starts ready.
    @State private var isCameraReady = AVCaptureDevice.authorizationStatus(for: .video) != .notDetermined

    /// The fold, when this is the open display of a folding iPhone in landscape.
    @State private var fold: CGRect?
    /// How far the middle of the whole screen is to the right of the middle of the area the Close button is laid out
    /// in, which stops short of a side status bar. 0 on other iPhones, where that area is the whole screen.
    @State private var centerShift: CGFloat = 0
    @State private var screenMidX: CGFloat = 0
    @State private var buttonAreaMidX: CGFloat = 0

    /// Side of the square viewfinder.
    private let viewfinderSize: CGFloat = 250
    /// How long the scanner takes to open fully, in seconds. The zoom transition gives no callback for when it
    /// ends, so this is its duration with a little to spare.
    private let openDuration = 0.7

    var body: some View {
        ZStack {
            // Fills the whole screen, side bars included, so this is where the screen's middle is.
            Color.black
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: { screenMidX = $0 }

            if isCameraReady {
                QRScannerView(
                    onCode: read,
                    onAccessDenied: { isCameraDenied = true }
                )
                .transition(.opacity)

                if isCameraDenied {
                    Text("Allow camera access in Settings to scan QR codes.")
                        .appFont(.small)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.horizontal, UISettings.spacingLarge * 2)
                } else {
                    ViewfinderCorners()
                        .stroke(.white, style: StrokeStyle(lineWidth: 1, lineCap: .butt, lineJoin: .miter))
                        .frame(width: viewfinderSize, height: viewfinderSize)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                }
            }
        }
        .ignoresSafeArea()
        // The fold, when this is the open display of a folding iPhone in landscape. Nil on other iPhones.
        .onGeometryChange(for: CGRect?.self) { DuoFold.verticalFold(in: $0) } action: { fold = $0 }
        // Cancelled by itself if the scanner is closed before it has opened.
        .task {
            guard !isCameraReady else { return }
            try? await Task.sleep(for: .seconds(openDuration))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.25)) { isCameraReady = true }
        }
        // At the bottom, where a thumb reaches it. On the open display of a folding iPhone, where the Scan button was,
        // so it closes from the same place it opened from.
        .overlay(alignment: fold == nil ? .bottom : .bottomLeading) {
            CloseButton {
                dismiss()
            }
            .padding(.bottom, fold == nil ? UISettings.spacingLarge : UISettings.spacingXS)
            // Centred on the whole screen, and so on the viewfinder, rather than between the safe areas: a side status
            // bar would otherwise leave it off centre. Padding on one side moves a centred view by half of it.
            .padding(.leading, fold.map { $0.maxX + UISettings.spacingXS } ?? max(2 * centerShift, 0))
            .padding(.trailing, fold == nil ? max(-2 * centerShift, 0) : 0)
        }
        .overlay {
            // Measures the area the button is laid out in, which is the same one the overlay above uses.
            Color.clear
                .allowsHitTesting(false)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: { buttonAreaMidX = $0 }
        }
        .onChange(of: screenMidX - buttonAreaMidX, initial: true) { _, shift in
            // Under a point is a rounding error, and 0 keeps other iPhones exactly as they were.
            centerShift = abs(shift) < 1 ? 0 : shift
        }
        .sensoryFeedback(.success, trigger: scannedCode) { _, code in code != nil }
        // The screen is black, so the status bar content stays white. The rest follows the device's light or dark setting.
        .lightStatusBarContent()
    }
}

extension ScanView {
    /// A code the camera read: an address goes to the caller, anything else says it isn't one.
    private func read(_ code: String) {
        guard BitcoinAddress.isValid(code) else {
            ToastCenter.shared.show("Not a valid Bitcoin address")
            return
        }
        scannedCode = code
        onAddress?(BitcoinAddress.extract(from: code))
    }
}

/// Four corner brackets that frame the area to point the camera at.
private struct ViewfinderCorners: Shape {
    func path(in rect: CGRect) -> Path {
        let length = min(rect.width, rect.height) * 0.2
        var path = Path()
        for (corner, dx, dy) in [
            (CGPoint(x: rect.minX, y: rect.minY), 1.0, 1.0),
            (CGPoint(x: rect.maxX, y: rect.minY), -1.0, 1.0),
            (CGPoint(x: rect.minX, y: rect.maxY), 1.0, -1.0),
            (CGPoint(x: rect.maxX, y: rect.maxY), -1.0, -1.0)
        ] {
            path.move(to: CGPoint(x: corner.x + dx * length, y: corner.y))
            path.addLine(to: corner)
            path.addLine(to: CGPoint(x: corner.x, y: corner.y + dy * length))
        }
        return path
    }
}
