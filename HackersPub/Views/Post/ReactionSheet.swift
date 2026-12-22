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

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 7)

    var body: some View {
        let groups = ReactionGroupIndex.standardGroupsByEmoji(entry.reactionGroups ?? [])

        VStack(spacing: 0) {
            ReactionSheetHeader(close: close)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    if let failure = model.failedReaction {
                        ReactionErrorFeedback(message: failure.message, retryTitle: PostL10n.retry) {
                            toggle(failure.emoji)
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text(NSLocalizedString("reaction.sheet.addReaction", comment: "Add reaction section title"))
                            .font(.subheadline)
                            .fontWeight(.semibold)

                        LazyVGrid(columns: columns, spacing: 8) {
                            ForEach(supportedReactionEmojis, id: \.self) { emoji in
                                ReactionEmojiButton(
                                    emoji: emoji,
                                    count: groups[emoji]?.totalCount ?? 0,
                                    isSelected: groups[emoji]?.viewerHasReacted == true,
                                    isDisabled: isSubmitting
                                ) {
                                    toggle(emoji)
                                }
                            }
                        }
                    }

                    ReactorsListView(model: model, retry: reload, onReactorSelected: onReactorSelected)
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

    private func toggle(_ emoji: String) {
        guard !isSubmitting else { return }
        isSubmitting = true
        // Ties the reaction to the account that is signed in now.
        Task.immediate {
            await model.toggle(
                emoji,
                on: entry,
                isAuthenticated: authManager.isAuthenticated,
                actions: actions,
                store: store
            )
            isSubmitting = false
        }
    }
}
