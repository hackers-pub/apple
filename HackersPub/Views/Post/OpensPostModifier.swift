import SwiftUI

/// Makes a card that has controls inside open a post.
private struct OpensPostModifier: ViewModifier {
    let isEnabled: Bool
    let cornerRadius: CGFloat
    let action: () -> Void

    func body(content: Content) -> some View {
        content
            .contentShape(.rect(cornerRadius: cornerRadius))
            .onTapGesture(perform: open)
            .accessibilityElement(children: .contain)
            .accessibilityActions {
                if isEnabled {
                    Button(PostL10n.openAction, action: action)
                }
            }
    }

    private func open() {
        if isEnabled {
            action()
        }
    }
}

extension View {
    func opensPost(isEnabled: Bool = true, cornerRadius: CGFloat, action: @escaping () -> Void) -> some View {
        modifier(OpensPostModifier(isEnabled: isEnabled, cornerRadius: cornerRadius, action: action))
    }
}
