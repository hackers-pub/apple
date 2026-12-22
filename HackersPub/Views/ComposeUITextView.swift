import UIKit

/// The text view of the composer. It takes the focus once, when it is on screen.
final class ComposeUITextView: UITextView {
    /// Runs after every layout pass. Scrolling and a change of size both lead to one.
    var onLayout: (() -> Void)?
    private var wantsFocus = false
    private var hasFocusedOnce = false

    func focusOnce() {
        guard !hasFocusedOnce else { return }
        wantsFocus = true
        focusIfPossible()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout?()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        focusIfPossible()
    }

    private func focusIfPossible() {
        guard wantsFocus, window != nil, isEditable else { return }
        wantsFocus = false
        hasFocusedOnce = true
        becomeFirstResponder()
    }
}
