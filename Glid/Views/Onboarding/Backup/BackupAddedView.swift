//
//  BackupAddedView.swift
//  Glid
//

import SwiftUI

/// The backup step when an iCloud backup is on already: the wallet being made goes into it, with no password to choose. It says it is being
/// added, then that it is added, and the person goes on or writes the recovery phrase down instead. It can't be gone back from once the
/// wallet is in the backup, but it can be come back to (from the recovery phrase): then it shows the wallet as added, with nothing done again.
struct BackupAddedView: View {
    /// Puts the wallet into the backup. True when it is in; when it isn't, whatever the person has to know has been said.
    let onAdd: () async -> Bool
    /// Whether the wallet is in the backup, which the screen around this one needs to know (it leaves its back arrow out).
    @Binding var isDone: Bool
    let onContinue: () -> Void
    /// Nil leaves "Write down recovery phrase" out, for a screen after which the flow has no recovery phrase to go on to.
    let onWriteDown: (() -> Void)?

    private enum Phase {
        case adding
        case added
        case failed
    }

    @State private var phase: Phase
    @State private var hasStarted: Bool
    /// Whether it is shown for the second time, with the wallet in the backup already. Kept as it was when the screen first appeared: the flow
    /// builds this view again once `isDone` is set, and then it must not count as a return, or the checkmark would skip its drawing and confetti.
    @State private var isReturn: Bool
    @Environment(\.isShortScreen) private var isShort
    /// Bottom padding that lifts the checkmark above the middle of the room it is centred in, by half as much.
    private let checkmarkLift = UISettings.sizeXL

    init(onAdd: @escaping () async -> Bool, isDone: Binding<Bool>, onContinue: @escaping () -> Void, onWriteDown: (() -> Void)? = nil) {
        self.onAdd = onAdd
        _isDone = isDone
        self.onContinue = onContinue
        self.onWriteDown = onWriteDown
        _isReturn = State(initialValue: isDone.wrappedValue)
        _phase = State(initialValue: isDone.wrappedValue ? .added : .adding)
        _hasStarted = State(initialValue: isDone.wrappedValue)
    }

    private var title: LocalizedStringKey {
        switch phase {
        case .adding: "Adding to your iCloud backup"
        case .added: "Added to your iCloud backup"
        case .failed: "Couldn't back up"
        }
    }

    private var message: LocalizedStringKey {
        switch phase {
        case .adding: "Just a moment."
        case .added: "This wallet is locked and kept with your others."
        case .failed: "Check your connection and try again. Or write down your recovery phrase."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                StepHeading(title: title, message: message)
                    .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: phase)

                // Centred in the room between the heading and the buttons.
                Spacer(minLength: 0)
                if phase != .failed {
                    SuccessCheckmark(isLoading: phase == .adding, isAlreadyDrawn: isReturn)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, checkmarkLift)
                        .accessibilityHidden(true)
                }
                Spacer(minLength: 0)
            }
            .stepContent()

            VStack(spacing: 0) {
                PillButton(phase == .failed ? "Try again" : "Continue", style: .black, size: .large) {
                    if phase == .failed { add() } else { onContinue() }
                }
                .disabled(phase == .adding)
                .opacity(phase == .adding ? 0.5 : 1)
                .animation(.easeOut(duration: StepTiming.buttonEnableFade), value: phase)
                .stepContent()

                if phase != .adding, let onWriteDown {
                    TextButton("Write down recovery phrase", action: onWriteDown)
                        .stepContent()
                }
            }
            .padding(.bottom, StepLayout.bottomInset(isShort: isShort))
        }
        .task {
            guard !hasStarted else { return }
            hasStarted = true
            add()
        }
    }

    private func add() {
        phase = .adding
        Task {
            let isIn = await onAdd()
            phase = isIn ? .added : .failed
            isDone = isIn
        }
    }
}
