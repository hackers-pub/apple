import SwiftUI

/// The "Who Reacted" section of the reaction sheet.
struct ReactorsListView: View {
    let model: ReactionSheetModel
    let retry: () -> Void
    let loadMore: (ReactionGroupInfo) -> Void
    let onReactorSelected: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(NSLocalizedString("reaction.sheet.reactors", comment: "Reaction reactors section title"))
                .font(.subheadline)
                .fontWeight(.semibold)

            if let error = model.loadError {
                ReactionErrorFeedback(
                    message: error.localizedDescription,
                    retryTitle: NSLocalizedString("reaction.info.error.retry", comment: "Retry loading reactors"),
                    onRetry: retry
                )
            }

            if model.isLoading {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text(NSLocalizedString("reaction.sheet.loadingReactors", comment: "Loading reactors message"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 18)
            } else if model.reactions.isEmpty, model.loadError == nil {
                ContentUnavailableView(
                    NSLocalizedString("reaction.empty", comment: "No reactions yet message"),
                    systemImage: "heart"
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
            } else {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(model.reactions) { reaction in
                        ReactorsGroupView(
                            group: reaction,
                            isLoadingMore: model.loadingGroupIDs.contains(reaction.id),
                            pageError: model.pageErrors[reaction.id],
                            loadMore: { loadMore(reaction) },
                            onReactorSelected: onReactorSelected
                        )
                    }
                }
            }
        }
    }
}
