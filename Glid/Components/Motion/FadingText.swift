//
//  FadingText.swift
//  Glid
//
//  Created by Lewis Webber on 26/10/2026.
//

import SwiftUI

/// Content that fades out fully before the new content fades in, rather than cross-fading. The content is drawn from
/// `value`, which is held back until the old content has faded out. Only a change of `key` fades: while the key stays the
/// same, a new value shows at once, so something that is typed into stays live.
struct FadingContent<Value: Equatable, Key: Equatable, Content: View>: View {
    let value: Value
    let key: Key
    @ViewBuilder let content: (Value) -> Content
    @State private var shown: Value
    @State private var shownKey: Key
    @State private var opacity = 1.0

    init(value: Value, key: Key, @ViewBuilder content: @escaping (Value) -> Content) {
        self.value = value
        self.key = key
        self.content = content
        _shown = State(initialValue: value)
        _shownKey = State(initialValue: key)
    }

    var body: some View {
        content(shown)
            .opacity(opacity)
            .task(id: value) {
                guard value != shown else {
                    // Changed back mid-fade: just bring the current content back.
                    withAnimation(.easeIn(duration: 0.2)) { opacity = 1 }
                    return
                }
                guard key != shownKey else {
                    // Same thing, only different: no fade.
                    shown = value
                    if opacity < 1 { withAnimation(.easeIn(duration: 0.2)) { opacity = 1 } }
                    return
                }
                withAnimation(.easeOut(duration: 0.15)) { opacity = 0 }
                try? await Task.sleep(for: .seconds(0.15))
                guard !Task.isCancelled else { return }
                shown = value
                shownKey = key
                withAnimation(.easeIn(duration: 0.2)) { opacity = 1 }
            }
    }
}

/// Text that fades out fully before the new text fades in, rather than cross-fading.
struct FadingText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        FadingContent(value: text, key: text) { Text($0) }
    }
}
