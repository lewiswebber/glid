//
//  KeyboardHolder.swift
//  Glid
//

import SwiftUI

/// A field with nothing in it, out of sight, that holds the focus (and so the keyboard) while a flow swaps one step's field for the next step's: focus rests on
/// it for the moment in between, so the keyboard doesn't go down and come back. Put it anywhere in the flow, and set `isFocused` before the swap.
struct KeyboardHolder: View {
    var isFocused: FocusState<Bool>.Binding

    var body: some View {
        TextField("", text: .constant(""))
            .focused(isFocused)
            .frame(width: 1, height: 1)
            .clipped()
            .opacity(0.01)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
