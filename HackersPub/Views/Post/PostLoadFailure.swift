import SwiftUI

/// Stands in for a post or a list that failed to load.
struct PostLoadFailure: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(
                NSLocalizedString("error.loadFailed.title", comment: "Load failure title"),
                systemImage: "exclamationmark.triangle"
            )
        } description: {
            Text(message)
        } actions: {
            Button(PostL10n.retry, action: retry)
                .buttonStyle(.bordered)
                .controlSize(.large)
        }
    }
}
