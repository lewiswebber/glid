//
//  AppAppearance.swift
//  Glid
//
//  Created by Lewis Webber on 03/11/2026.
//

import SwiftUI
import UIKit

/// Whether the app follows the device's light or dark setting, or is always one of them. Picked in the theme switcher
/// and kept between launches, stored as its raw value under `AppAppearance.storageKey`.
enum AppAppearance: String {
    case system
    case light
    case dark

    /// The key it is stored under, for `@AppStorage`.
    static let storageKey = "appearance"

    /// The style to give the window: light or dark, or `.unspecified` to follow the device. For `windowAppearance`.
    var userInterfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var icon: PillIcon {
        switch self {
        case .system: .appearanceSystem
        case .light: .sun
        case .dark: .moon
        }
    }

    /// The one after this, going round: system, light, dark, and system again.
    var next: AppAppearance {
        switch self {
        case .system: .light
        case .light: .dark
        case .dark: .system
        }
    }
}
