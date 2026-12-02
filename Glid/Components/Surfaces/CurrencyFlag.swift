//
//  CurrencyFlag.swift
//  Glid
//

import SwiftUI

/// A currency's flag as a circle: the flag image (see `Currency`), cropped to one.
struct CurrencyFlag: View {
    let currency: Currency

    var body: some View {
        Image("flag_\(currency.countryCode)")
            .resizable()
            .scaledToFill()
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}
