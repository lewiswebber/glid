//
//  AddressEntryButtons.swift
//  Glid
//

import SwiftUI

/// The row under a Bitcoin address field: Scan on the left (which becomes Next once the field holds an address), Paste, and Close, as the send flow has them.
/// With an address in the field (`isReady`) Paste collapses away and Scan, now Next, grows into the space. Widths are set explicitly, since a fill can't
/// animate into a fixed size. It owns the scanner (which grows out of the button and shrinks back into it), the paste and the haptics; the screen owns
/// the address and says when it is `isReady` (see `syncsAddressReady`).
struct AddressEntryButtons: View {
    @Binding var address: String
    let isReady: Bool
    /// Called by Next. The screen checks the address again before it goes on.
    let onNext: () -> Void
    let onClose: () -> Void
    /// Called as the scanner opens (the keyboard goes down with it) and once it has closed (the keyboard may come back).
    let onScannerOpen: () -> Void
    let onScannerClose: () -> Void

    @State private var isScanning = false
    /// Counts pastes, to trigger the haptic.
    @State private var pasteCount = 0
    @Namespace private var namespace
    @Environment(\.isScreenMasked) private var isScreenMasked

    private static let scanTransitionID = "scan"
    /// How long the scanner takes to zoom back into its button, tuned by eye to the system's transition.
    private let scannerCloseDuration = 0.7

    var body: some View {
        GeometryReader { proxy in
            let circle = UISettings.sizeXL
            // The gap after Paste goes with it, but the one before Close stays.
            let gaps = (isReady ? 1 : 2) * UISettings.spacingXS
            let free = proxy.size.width - circle - gaps
            let pasteWidth = isReady ? 0 : free / 2

            HStack(spacing: 0) {
                mainButton
                    .sized(width: free - pasteWidth)
                    // The scanner grows out of this button and shrinks back into it, whatever its width.
                    .matchedTransitionSource(id: Self.scanTransitionID, in: namespace) { source in
                        source.clipShape(.rect(cornerRadius: UISettings.sizeXL / 2))
                    }
                    .padding(.trailing, UISettings.spacingXS)

                PillButton("Paste", icon: .paste, style: .flat, action: paste)
                    .sized(width: pasteWidth, showsTitle: !isReady)
                    .opacity(isReady ? 0 : 1)
                    .allowsHitTesting(!isReady)
                    .accessibilityHidden(isReady)
                    .padding(.trailing, isReady ? 0 : UISettings.spacingXS)

                CloseButton(style: .flat, action: onClose)
            }
        }
        .frame(height: UISettings.sizeXL)
        .fullScreenCover(isPresented: $isScanning) {
            ScanView(onAddress: scanned)
                .presentationBackground(.black)
                .navigationTransition(.zoom(sourceID: Self.scanTransitionID, in: namespace))
        }
        .closesForPrivacy($isScanning)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: isReady)
        .sensoryFeedback(.impact(weight: .light), trigger: pasteCount)
        // Back from the scanner, the screen decides about the keyboard (it stays down when an address was scanned).
        .onChange(of: isScanning) { _, isScanning in
            if !isScanning { onScannerClose() }
        }
        // The screen is square again once the scanner has zoomed back. The cover's `onDismiss` can't be used here: it
        // fires as the zoom starts, which showed the square corners for a moment.
        .task(id: isScanning) {
            guard !isScanning else { return }
            try? await Task.sleep(for: .seconds(scannerCloseDuration))
            guard !Task.isCancelled else { return }
            isScreenMasked.wrappedValue = false
        }
    }

    /// Scan, which becomes Next once the field holds an address.
    private var mainButton: PillButton {
        if isReady {
            PillButton("Next", icon: .next, iconIsTrailing: true, style: .black, action: onNext)
        } else {
            PillButton("Scan", icon: .scan, style: .black, action: openScanner)
        }
    }

    private func openScanner() {
        onScannerOpen()
        isScreenMasked.wrappedValue = true
        isScanning = true
    }

    /// An address the scanner read (it says itself when a code isn't one, and keeps looking). It fills the field, and the
    /// scanner closes on the Next button that appears with it.
    private func scanned(_ found: String) {
        address = found
        isScanning = false
    }

    private func paste() {
        guard let pasted = UIPasteboard.general.string else {
            ToastCenter.shared.show("Nothing to paste.", kind: .warning)
            return
        }
        address = BitcoinAddress.extract(from: pasted)
        pasteCount += 1
    }
}

extension View {
    /// Keeps `isReady` at whether `address` holds something that looks like a Bitcoin address, set in an animation so the buttons morph. A multi-line
    /// field takes Return as a new line, and an address has none: it is taken out and `onSubmit` is called instead.
    func syncsAddressReady(address: Binding<String>, isReady: Binding<Bool>, onSubmit: @escaping () -> Void) -> some View {
        onChange(of: address.wrappedValue) {
            if address.wrappedValue.contains(where: \.isNewline) {
                address.wrappedValue.removeAll(where: \.isNewline)
                onSubmit()
            }
            let ready = BitcoinAddress.isValid(address.wrappedValue)
            guard ready != isReady.wrappedValue else { return }
            withAnimation(.smooth(duration: 0.45)) { isReady.wrappedValue = ready }
        }
    }
}
