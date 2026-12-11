//
//  CopyConfirmation.swift
//  Glid
//

import Observation
import SwiftUI

/// Copies text to the pasteboard and says so for a moment: `didCopy` is true for `duration`, for a label that reads "Copied", and `count` changes
/// with each copy, for the haptic. Copying again starts the wait over. Held as `@State` by the view.
@Observable
@MainActor
final class CopyConfirmation {
    private(set) var didCopy = false
    private(set) var count = 0
    @ObservationIgnored private var task: Task<Void, Never>?

    /// How long it says it has copied.
    private let duration = 1.5

    func copy(_ text: String) {
        UIPasteboard.general.string = text
        count += 1
        task?.cancel()
        withAnimation(.smooth(duration: 0.2)) { didCopy = true }
        task = Task {
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            withAnimation(.smooth(duration: 0.2)) { didCopy = false }
        }
    }
}
