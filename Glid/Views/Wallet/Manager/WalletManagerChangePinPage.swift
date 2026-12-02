//
//  WalletManagerChangePinPage.swift
//  Glid
//

import SwiftUI

/// Choosing a new PIN in the wallet manager, after the old one (or Face ID) has been asked for: the new one, then once more to
/// confirm it, then the reminder sheet that it can't be recovered. The same screens as choosing the first PIN, with the words for a
/// new one.
struct WalletManagerChangePinPage: View {
    /// Called once the new PIN is kept and the reminder has been seen.
    let onDone: () -> Void

    @State private var newPin = ""
    @State private var isConfirming = false
    @State private var showsReminder = false
    @Environment(\.themeVariant) private var variant

    var body: some View {
        PinView(isConfirming: isConfirming, expectedPin: isConfirming ? newPin : nil, isChangingPin: true) { pin in
            if isConfirming {
                AppLock.shared.setPIN(pin)
                showsReminder = true
            } else {
                newPin = pin
                isConfirming = true
            }
        }
        .pinReminderSheet(isPresented: $showsReminder, variant: variant, onAcknowledge: onDone)
    }
}
