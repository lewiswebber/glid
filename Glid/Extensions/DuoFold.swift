//
//  DuoFold.swift
//  Glid
//

import SwiftUI

/// The fold of a folding iPhone, read from the system's reserved regions. Every other device has none, so
/// layouts that depend on it fall back to their usual form there.
enum DuoFold {
    /// The fold when it runs top to bottom, i.e. the open display in landscape, in the proxy's coordinates.
    /// Inactive folds count too, so the layout keeps its two sides when the phone lies flat as well as half-folded.
    /// Nil on devices without a fold, and before iOS 27.1.
    static func verticalFold(in proxy: GeometryProxy) -> CGRect? {
        if #available(iOS 27.1, *) {
            return proxy.reservedRegions(kind: .division, options: .includeInactive)
                .map(\.frame)
                .first { $0.height > $0.width }
        }
        return nil
    }
}
