//
//  LoadingProgress.swift
//  Glid
//

import Observation

/// How far a piece of work has got, for `LoadingProgressView`. The work reports from wherever it runs (`reporter` can be
/// called from any thread); the view reads `fraction` on the main actor. It only ever moves forward: work that starts over
/// (a second server tried after the first failed) doesn't take the bar back.
@Observable
final class LoadingProgress {
    /// How much is done, 0 to 1.
    private(set) var fraction = 0.0

    /// What `fraction` moves in: 0.1 shows 0, 10, 20% and so on, however finely the work reports, so the digits can roll from one
    /// to the next. 0 shows every report as it comes. Done (1) always shows as done.
    private let step: Double

    init(step: Double = 0) {
        self.step = step
    }

    /// Sets how much is done, unless that is less than it was.
    func report(_ newFraction: Double) {
        let clamped = min(max(newFraction, 0), 1)
        // The small addition keeps 0.3, which divides by 0.1 to just under 3, from falling a step short.
        let shown = step > 0 && clamped < 1 ? (clamped / step + 1e-9).rounded(.down) * step : clamped
        fraction = max(fraction, shown)
    }

    /// `report`, for work that runs off the main actor.
    var reporter: @Sendable (Double) -> Void {
        { [self] newFraction in
            Task { @MainActor in report(newFraction) }
        }
    }
}
