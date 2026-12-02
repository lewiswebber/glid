//
//  KeyboardHeight.swift
//  Glid
//

import SwiftUI

extension View {
    /// Keeps `height` at how far the keyboard rises from the bottom of the screen, or 0 while it is down, changing over the
    /// time the keyboard takes. For a view that keeps clear of the keyboard itself, as the wallet screen ignores the
    /// safe area, keyboard included.
    func tracksKeyboard(height: Binding<CGFloat>) -> some View {
        modifier(KeyboardHeightModifier(height: height))
    }
}

private struct KeyboardHeightModifier: ViewModifier {
    @Binding var height: CGFloat

    func body(content: Content) -> some View {
        content
            .task {
                for await notification in NotificationCenter.default.notifications(named: UIResponder.keyboardWillShowNotification) {
                    let frame = (notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue
                    move(to: frame?.height ?? 0, notification: notification)
                }
            }
            .task {
                for await notification in NotificationCenter.default.notifications(named: UIResponder.keyboardWillHideNotification) {
                    move(to: 0, notification: notification)
                }
            }
    }

    private func move(to newHeight: CGFloat, notification: Notification) {
        let duration = notification.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? 0.25
        withAnimation(.smooth(duration: duration)) { height = newHeight }
    }
}
