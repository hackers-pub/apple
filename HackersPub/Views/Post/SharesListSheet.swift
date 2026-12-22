import SwiftUI

/// Who shared a post.
struct SharesListSheet: View {
    @State private var state: EngagementListSheetState<ShareActorInfo>
    @Environment(\.dismiss) private var dismiss
    @Environment(NavigationCoordinator.self) private var navigationCoordinator

    init(postID: String) {
        _state = State(
            initialValue: EngagementListSheetState(id: \.id) { cursor in
                await PostEngagementSheetLoader.shares(postID: postID, after: cursor)
            }
        )
    }

    var body: some View {
        NavigationStack {
            List {
                if state.items.isEmpty {
                    VStack {
                        if let message = state.initialErrorMessage {
                            EngagementListFailure(message: message, retry: reload)
                        } else if state.isLoadingInitial || !state.hasAttemptedInitialLoad {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                        } else {
                            ContentUnavailableView(
                                PostEngagementSheetL10n.sharesEmpty,
                                systemImage: "person.2.slash"
                            )
                        }
                    }
                    .listRowSeparator(.hidden)
                } else {
                    ForEach(state.items) { actor in
                        Button {
                            open(actor)
                        } label: {
                            ActorRow(
                                name: actor.name,
                                handle: actor.handle,
                                avatarUrl: actor.avatarUrl,
                                avatarSize: 40,
                                nameWeight: .semibold
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    EngagementListFooter(state: state, loadMoreTitle: PostEngagementSheetL10n.sharesLoadMore)
                        .listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
            .refreshable {
                await state.reload()
            }
            .navigationTitle(PostEngagementSheetL10n.sharesTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(ReactionL10n.close, systemImage: "xmark", action: close)
                }
            }
        }
        .task {
            await state.loadInitialIfNeeded()
        }
        .onDisappear(perform: state.cancelPendingLoads)
    }

    private func reload() {
        Task {
            await state.reload()
        }
    }

    private func open(_ actor: ShareActorInfo) {
        dismiss()
        navigationCoordinator.navigateToProfile(handle: actor.handle)
    }

    private func close() {
        dismiss()
    }
}
