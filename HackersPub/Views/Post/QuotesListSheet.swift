import SwiftUI

/// The posts that quote a post.
struct QuotesListSheet: View {
    let onPostSelected: (String) -> Void
    @State private var state: EngagementListSheetState<PostEngagementSheetLoader.Quote>
    @Environment(\.dismiss) private var dismiss
    @State private var visibility = PostRowVisibility()

    init(postID: String, onPostSelected: @escaping (String) -> Void) {
        self.init(onPostSelected: onPostSelected) { cursor in
            await PostEngagementSheetLoader.quotes(postID: postID, after: cursor)
        }
    }

    init(
        onPostSelected: @escaping (String) -> Void,
        loader: @escaping EngagementListSheetState<PostEngagementSheetLoader.Quote>.Loader
    ) {
        self.onPostSelected = onPostSelected
        _state = State(initialValue: EngagementListSheetState(id: \.id, loader: loader))
    }

    /// Without posts that were deleted or whose author is blocked.
    private var visibleQuotes: [PostEngagementSheetLoader.Quote] {
        state.items.filter { !visibility.isHidden(PostRowSubject(post: $0)) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 0) {
                    if state.items.isEmpty {
                        VStack {
                            if let message = state.initialErrorMessage {
                                PostLoadFailure(message: message, retry: reload)
                            } else if state.isLoadingInitial || !state.hasAttemptedInitialLoad {
                                ProgressView()
                            } else {
                                ContentUnavailableView(
                                    PostEngagementSheetL10n.quotesEmpty,
                                    systemImage: "quote.bubble"
                                )
                            }
                        }
                        .padding()
                    } else {
                        ForEach(visibleQuotes, id: \.id) { quote in
                            VStack(spacing: 0) {
                                QuoteRow(quote: quote) {
                                    onPostSelected(quote.id)
                                }
                                Divider()
                                    .padding(.horizontal)
                            }
                        }

                        EngagementListFooter(state: state, loadMoreTitle: PostEngagementSheetL10n.quotesLoadMore)
                            .padding(.horizontal)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
            .refreshable {
                await state.reload()
            }
            .navigationTitle(PostEngagementSheetL10n.quotesTitle)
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
        .onReceive(
            NotificationCenter.default.publisher(for: .postContentDidChange),
            perform: visibility.handlePostContentNotification
        )
        .onDisappear(perform: state.cancelPendingLoads)
    }

    private func reload() {
        Task {
            await state.reload()
        }
    }

    private func close() {
        dismiss()
    }
}
