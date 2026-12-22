import SwiftUI

/// The end of an engagement list: progress, a failure, or a button for more.
struct EngagementListFooter<Item: Sendable>: View {
    let state: EngagementListSheetState<Item>
    let loadMoreTitle: String

    var body: some View {
        VStack(spacing: 8) {
            if state.isLoadingMore {
                ProgressView()
            } else if let message = state.footerErrorMessage {
                Text(PostEngagementSheetL10n.paginationFailure)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button(PostEngagementSheetL10n.retry, action: retry)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            } else if state.hasMore {
                Button(action: loadMore) {
                    Text(loadMoreTitle)
                        .minimumHitTarget()
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }

    private func loadMore() {
        Task {
            await state.loadMore()
        }
    }

    private func retry() {
        Task {
            await state.retryVisibleError()
        }
    }
}
