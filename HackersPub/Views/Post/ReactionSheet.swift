import SwiftUI

/// Adds and removes the viewer's reactions and lists who reacted.
struct ReactionSheet: View {
    let entry: PostInteractionEntry
    @Binding var isSubmitting: Bool
    let actions: PostActionCoordinator
    let onReactorSelected: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.postInteractionStore) private var store
    @Environment(AuthManager.self) private var authManager
    @State private var model = ReactionSheetModel()

    var body: some View {
        VStack(spacing: 0) {
            ReactionSheetHeader(close: close)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    if let failure = model.failedReaction {
                        ReactionErrorFeedback(message: failure.message, retryTitle: PostL10n.retry) {
                            toggle(failure.reaction)
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text(NSLocalizedString("reaction.sheet.addReaction", comment: "Add reaction section title"))
                            .font(.subheadline)
                            .fontWeight(.semibold)

                        ReactionPickerGrid(groups: entry.reactionGroups ?? [], isDisabled: isSubmitting, toggle: toggle)
                    }

                    ReactorsListView(
                        model: model,
                        retry: reload,
                        loadMore: loadMoreReactors,
                        onReactorSelected: onReactorSelected
                    )
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
        }
        .task {
            await model.load(postID: entry.postID, store: store)
        }
    }

    private func close() {
        dismiss()
    }

    private func reload() {
        Task {
            await model.load(postID: entry.postID, store: store)
        }
    }

    private func loadMoreReactors(of group: ReactionGroupInfo) {
        Task {
            await model.loadMoreReactors(of: group.id, postID: entry.postID)
        }
    }

    private func toggle(_ reaction: ReactionIdentity) {
        guard !isSubmitting else { return }
        isSubmitting = true
        // Ties the reaction to the account that is signed in now.
        Task.immediate {
            await model.toggle(
                reaction,
                on: entry,
                isAuthenticated: authManager.isAuthenticated,
                actions: actions,
                store: store
            )
            isSubmitting = false
        }
    }
}
