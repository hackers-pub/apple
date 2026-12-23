import SwiftUI

extension View {
    /// Keeps the lines of a list readable in a wide window. Every feed uses the
    /// same width, so switching between them does not move the text.
    func readableFeedWidth() -> some View {
        modifier(ReadableFeedWidth())
    }
}

private struct ReadableFeedWidth: ViewModifier {
    @Environment(\.feedMaximumWidth) private var feedMaximumWidth

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: feedMaximumWidth ?? .infinity)
            .frame(maxWidth: .infinity)
    }
}
