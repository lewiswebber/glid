//
//  WalletActionBar.swift
//  Glid
//
//  Created by Lewis Webber on 26/10/2026.
//

import SwiftUI

/// The scan, send and receive buttons.
struct WalletActionBar: View {
    /// Whether Send looks enabled. A disabled Send still reports its tap, so the screen can say why it can't be used.
    var isSendEnabled = true
    /// Called when Send is tapped.
    let onSend: () -> Void
    /// Called when Receive is tapped.
    let onReceive: () -> Void
    /// Called with the address in a QR code that was scanned, as the scanner closes.
    let onScanned: (String) -> Void
    @State private var isScanning = false
    @Environment(\.isScreenMasked) private var isScreenMasked
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: UISettings.spacingXS) {
            PillButton(icon: .scan, accessibilityLabel: "Scan", style: .black) {
                isScreenMasked.wrappedValue = true
                isScanning = true
            }
            // The scanner grows out of this button and shrinks back into it.
            .matchedTransitionSource(id: Self.scanTransitionID, in: namespace) { source in
                // Only rounded rectangles are supported, so a corner radius of half the size makes the circle.
                source.clipShape(.rect(cornerRadius: UISettings.sizeXL / 2))
            }

            PillButton("Send", icon: .send, action: onSend)
                .opacity(isSendEnabled ? 1 : 0.4)

            PillButton("Receive", icon: .plus, action: onReceive)
        }
        // The screen is square again once the scanner has gone.
        .fullScreenCover(isPresented: $isScanning, onDismiss: { isScreenMasked.wrappedValue = false }) {
            ScanView(onAddress: { address in
                isScanning = false
                onScanned(address)
            })
                // The cover's own background is white in light mode, and it shows at the edges during the zoom.
                .presentationBackground(.black)
                .navigationTransition(.zoom(sourceID: Self.scanTransitionID, in: namespace))
        }
        .closesForPrivacy($isScanning)
    }

    private static let scanTransitionID = "scan"
}
