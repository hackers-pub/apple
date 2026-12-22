import SwiftUI

/// The last item of a paged list. Place it after the rows inside a lazy
/// container: it asks for the next page when it comes on screen, so rows need no
/// trigger of their own.
struct PagingFooter<Cursor: Hashable & Sendable>: View {
    let loader: PagedLoader<Cursor>

    var body: some View {
        VStack(spacing: 8) {
            // A new identity after each request makes the trigger appear again if
            // it is still on screen.
            Color.clear
                .frame(height: 1)
                .onAppear(perform: loader.lastRowAppeared)
                .id(loader.finishedRequestCount)
                .accessibilityHidden(true)
            status
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var status: some View {
        switch loader.phase {
        case .loading(.after):
            ProgressView()
                .accessibilityLabel(NSLocalizedString("paging.loading", comment: "Loading the next page"))
                .padding()
        case let .failed(.after, error):
            VStack(spacing: 4) {
                Text(error.localizedDescription)
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    .multilineTextAlignment(.center)
                Button(action: loader.retry) {
                    Text(NSLocalizedString("common.retry", comment: "Retry button"))
                        .minimumHitTarget()
                }
            }
            .padding()
        case .paused:
            Button(action: loader.retry) {
                Text(NSLocalizedString("paging.loadMore", comment: "Load the next page"))
                    .minimumHitTarget()
            }
            .padding()
        case .idle, .exhausted, .loading(.first), .failed(.first, _):
            EmptyView()
        }
    }
}
