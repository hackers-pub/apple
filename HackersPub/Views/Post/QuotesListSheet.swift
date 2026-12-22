import SwiftUI

/// The posts that quote a post.
struct QuotesListSheet: View {
    let onPostSelected: (String) -> Void
    @State private var state: EngagementListSheetState<PostEngagementSheetLoader.Quote>
    @Environment(\.dismiss) private var dismiss

    init(postID: String, onPostSelected: @escaping (String) -> Void) {
        self.onPostSelected = onPostSelected
        _state = State(
            initialValue: EngagementListSheetState(id: \.id) { cursor in
                await PostEngagementSheetLoader.quotes(postID: postID, after: cursor)
            }
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 0) {
                    if state.items.isEmpty {
                        VStack {
                            if let message = state.initialErrorMessage {
                                EngagementListFailure(message: message, retry: reload)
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
                        ForEach(state.items, id: \.id) { quote in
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
