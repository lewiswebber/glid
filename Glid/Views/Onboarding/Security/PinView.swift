//
//  PinView.swift
//  Glid
//

import SwiftUI

/// Entering a PIN on a keypad, to choose it or, when `isConfirming`, to confirm it. The dots fill as digits go in, and
/// the step is done when the last one does. A confirmation that doesn't match `expectedPin` shakes the dots and turns
/// them red, then starts over. The same view serves both, so the keypad stays as it is when one gives way to the other;
/// only the heading and the dots come in again.
///
/// It also serves the lock screen (`LockView`), with `check` set: a complete PIN is then checked against the app's own, a wrong one
/// shakes the dots, and after too many in a row the keypad is shut with a countdown until the next try. The lock screen has no
/// heading of its own here (`showsHeading`): what the heading would say is passed up through `status` for it to show at the top.
struct PinView: View {
    let isConfirming: Bool
    /// The PIN the entry has to match, when confirming one.
    var expectedPin: String?
    /// Whether the PIN replaces an existing one, which the heading says.
    var isChangingPin = false
    /// Whether the heading is drawn. Without it only the dots and the keypad are.
    var showsHeading = true
    /// The scale the keypad's keys come in from. See `KeypadTiming`.
    var keypadStartScale = KeypadTiming.pinStartScale
    /// What is wrong while something is (a wrong PIN, the wait after too many), and nil when nothing is. For a screen that shows it
    /// somewhere other than under the heading.
    var status: Binding<PinProblem?>?
    /// Checks a complete PIN against the app's own instead of `expectedPin`, and says what came of it.
    var check: ((String) -> AppLock.PINResult)?
    /// Called with the PIN once it is complete (and matches `expectedPin`, if there is one).
    let onComplete: (String) -> Void

    @Environment(\.stepForeground) private var foreground
    @Environment(\.isShortScreen) private var isShort
    @State private var pin = ""
    /// True while a PIN that didn't match is shown as such, before the entry starts over.
    @State private var hasMismatch = false
    /// Counts mismatches, to trigger the shake and the haptic.
    @State private var mismatchCount = 0
    /// What was wrong with the PIN shown as wrong: the confirmation not matching, or not being the app's.
    @State private var rejection = PinProblem.mismatch
    /// Until when the keypad is shut after too many wrong PINs, and the time the countdown goes by.
    @State private var lockedUntil: Date?
    @State private var now = Date()

    private var title: LocalizedStringKey {
        switch (isConfirming, isChangingPin) {
        case (true, true): "Confirm your new pin"
        case (true, false): "Confirm your pin"
        case (false, true): "Choose your new pin"
        case (false, false): "Choose your pin"
        }
    }

    private var message: LocalizedStringKey {
        if isConfirming { return "Enter it once more to make sure." }
        return isChangingPin
            ? "It replaces your old one. You'll use it to open the app and approve sends."
            : "You'll use it to open the app and approve sends."
    }

    /// Whether the keypad is shut, waiting out the time after too many wrong PINs.
    private var isLockedOut: Bool {
        lockedUntil.map { $0 > now } ?? false
    }

    /// What is wrong, if anything: the countdown while shut, or why a PIN was refused.
    private var problem: PinProblem? {
        if isLockedOut, let lockedUntil { return .waiting(seconds: Int(lockedUntil.timeIntervalSince(now).rounded(.up))) }
        return hasMismatch ? rejection : nil
    }

    /// What is under the title: what is wrong, or the usual words.
    private var shownMessage: LocalizedStringKey {
        switch problem {
        case .mismatch: "The PINs don't match. Try again."
        case .wrong: "Wrong PIN"
        case .waiting(let seconds): "Try again in \(seconds) seconds"
        case nil: message
        }
    }

    private let pinLength = 4
    /// The dots' diameter from the design: between the sizes of `UISettings` (`sizeXS` 8, `sizeSmall` 24).
    private let dotSize: CGFloat = 17

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                if showsHeading {
                    StepHeading(
                        title: title,
                        message: shownMessage,
                        isError: hasMismatch || isLockedOut,
                        // The dots are centred below it: the messages differ in length, and they shouldn't move.
                        reservedMessageLines: 2
                    )
                }

                // Centred in the room between the heading and the keypad.
                Spacer(minLength: 0)
                dots
                    .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            }
            .stepContent()
            // New content for each stage; the one before it is gone at once.
            .id(isConfirming)
            .transition(.identity)

            Keypad(
                canDelete: !pin.isEmpty,
                isDisabled: hasMismatch || isLockedOut,
                isFlat: true,
                startScale: keypadStartScale,
                onKey: addDigit,
                onDelete: deleteDigit
            )
                .padding(.bottom, StepLayout.bottomInset(isShort: isShort))
        }
        // Each stage starts with an empty entry.
        .onChange(of: isConfirming) {
            pin = ""
            hasMismatch = false
        }
        .task(id: pin) {
            guard pin.count == pinLength else { return }
            do { try await Task.sleep(for: .seconds(OnboardingTiming.pinCompletionDelay)) } catch { return }
            if let check {
                switch check(pin) {
                case .accepted:
                    onComplete(pin)
                case .wrong:
                    await reject(as: .wrong)
                case .lockedOut(let until):
                    now = .now
                    lockedUntil = until
                    await reject(as: .wrong)
                }
            } else if let expectedPin, pin != expectedPin {
                await reject(as: .mismatch)
            } else {
                onComplete(pin)
            }
        }
        // Back in after the app was away, the wait that was running is still running.
        .onAppear {
            if check != nil, let until = AppLock.shared.lockedUntil, until > .now {
                now = .now
                lockedUntil = until
            }
        }
        // What is wrong goes up to the screen that shows it, if it isn't under the heading.
        .onChange(of: problem) { status?.wrappedValue = problem }
        // The countdown, until the keypad opens again.
        .task(id: lockedUntil) {
            while let until = lockedUntil, until > .now {
                now = .now
                // To the next whole second left, not a second after the last tick: a tick that is late each time makes the count
                // hold for a moment, then jump.
                let untilNextSecond = until.timeIntervalSinceNow.truncatingRemainder(dividingBy: 1)
                do { try await Task.sleep(for: .seconds(untilNextSecond > 0.02 ? untilNextSecond : 1)) } catch { return }
            }
            lockedUntil = nil
        }
        .sensoryFeedback(.impact(weight: .light), trigger: pin)
        .sensoryFeedback(.error, trigger: mismatchCount)
    }

    private var dots: some View {
        HStack(spacing: UISettings.spacingSmall) {
            ForEach(0..<pinLength, id: \.self) { index in
                Circle()
                    .fill(dotColor(filled: index < pin.count))
                    .frame(width: dotSize, height: dotSize)
            }
        }
        .animation(.easeOut(duration: OnboardingTiming.dotFade), value: pin.count)
        .animation(.easeOut(duration: OnboardingTiming.dotFade), value: hasMismatch)
        .keyframeAnimator(initialValue: 0.0, trigger: mismatchCount) { dots, offset in
            dots.offset(x: offset)
        } keyframes: { _ in
            KeyframeTrack {
                let distance = OnboardingTiming.shakeDistance
                let swing = OnboardingTiming.shakeSwing
                LinearKeyframe(-distance, duration: swing / 2)
                LinearKeyframe(distance, duration: swing)
                LinearKeyframe(-distance * 0.6, duration: swing)
                LinearKeyframe(distance * 0.6, duration: swing)
                LinearKeyframe(0, duration: swing / 2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(pin.count) of \(pinLength) digits entered")
    }

    private func dotColor(filled: Bool) -> Color {
        if hasMismatch { return .red }
        return foreground.opacity(filled ? 1 : 0.15)
    }

    private func addDigit(_ digit: String) {
        guard pin.count < pinLength, !hasMismatch, !isLockedOut else { return }
        pin.append(digit)
    }

    private func deleteDigit() {
        guard !pin.isEmpty else { return }
        pin.removeLast()
    }

    /// Shows the PIN as wrong for a moment, as `problem`, then clears it.
    private func reject(as problem: PinProblem) async {
        rejection = problem
        hasMismatch = true
        mismatchCount += 1
        do { try await Task.sleep(for: .seconds(OnboardingTiming.mismatchDuration)) } catch { return }
        pin = ""
        hasMismatch = false
    }
}
