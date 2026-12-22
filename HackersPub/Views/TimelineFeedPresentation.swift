import SwiftUI

enum TimelineFeedPresentationPhase: Equatable {
    case initialLoading
    case emptyError(String)
    case empty
    case content
}

struct TimelineFeedPresentationState: Equatable {
    let phase: TimelineFeedPresentationPhase
    let showsLoadNewer: Bool
    let isLoadingNewer: Bool
    let isLoadingMore: Bool
    /// Shown above the rows: the top of the feed could not be updated.
    let topErrorMessage: String?
    /// Shown below the rows: older posts could not be loaded.
    let inlineErrorMessage: String?

    init(timelineState: TimelineState<some Any>) {
        let isFetchingFirstRows = timelineState.isInitialLoading || timelineState.isLoadingMore
        if isFetchingFirstRows && timelineState.edges.isEmpty {
            // An older page fetched past a fully filtered first page is still
            // the first visible content.
            phase = .initialLoading
        } else if let errorMessage = timelineState.errorMessage,
                  timelineState.edges.isEmpty,
                  !timelineState.isOlderPaginationStalled {
            phase = .emptyError(errorMessage)
        } else if timelineState.edges.isEmpty {
            // A stalled continuation is exhausted for display purposes. The empty
            // state's Retry starts over from the first page.
            phase = .empty
        } else {
            phase = .content
        }

        showsLoadNewer = timelineState.hasPreviousPage
        isLoadingNewer = timelineState.isLoadingNewer
        isLoadingMore = timelineState.isLoadingMore
        let errorMessage = timelineState.edges.isEmpty ? nil : timelineState.errorMessage
        let isOlderFailure = timelineState.failedRequestKind == .older
        topErrorMessage = isOlderFailure ? nil : errorMessage
        inlineErrorMessage = isOlderFailure ? errorMessage : nil
    }
}

struct TimelineLoadMoreTriggerState: Equatable {
    private(set) var visibleRowIDs: Set<String> = []

    func isBottomRowVisible(lastRowID: String?) -> Bool {
        guard let lastRowID else { return false }
        return visibleRowIDs.contains(lastRowID)
    }

    mutating func rowDidAppear(
        rowID: String,
        lastRowID: String?,
        canLoadMore: Bool,
        failedRequestKind: TimelineRequestKind?
    ) -> Bool {
        visibleRowIDs.insert(rowID)
        guard rowID == lastRowID else { return false }
        return canLoadMore && failedRequestKind != .older
    }

    mutating func rowDidDisappear(rowID: String) {
        visibleRowIDs.remove(rowID)
    }

    func shouldAutoTriggerOnCanLoadMoreChange(
        lastRowID: String?,
        canLoadMore: Bool,
        failedRequestKind: TimelineRequestKind?
    ) -> Bool {
        canLoadMore && isBottomRowVisible(lastRowID: lastRowID) && failedRequestKind != .older
    }
}

struct TimelineFeedContent<
    Edge,
    Post: PostProtocol & ReactionCapablePostProtocol,
    Sharer: ActorProtocol
>: View where Post.SharedPostType: ReactionCapablePostProtocol {
    let timelineState: TimelineState<Edge>
    @Binding var scrollPositionID: String?
    let emptyText: TimelineEmptyText
    let edgeID: KeyPath<Edge, String>
    let post: (Edge) -> Post
    let sharer: (Edge) -> Sharer?
    let added: (Edge) -> String?
    let retry: () -> Void
    let refresh: @MainActor () async -> Void
    let loadNewer: () -> Void
    let loadMore: () -> Void
    @State private var loadMoreTrigger = TimelineLoadMoreTriggerState()
    @Environment(\.feedMaximumWidth) private var feedMaximumWidth

    private var presentation: TimelineFeedPresentationState {
        TimelineFeedPresentationState(timelineState: timelineState)
    }

    private var lastEdgeID: String? {
        timelineState.edges.last?[keyPath: edgeID]
    }

    var body: some View {
        switch presentation.phase {
        case .initialLoading:
            ProgressView()
        case let .emptyError(errorMessage):
            LoadFailureView(message: errorMessage, retry: retry)
        case .empty:
            RefreshableEmptyState(
                title: emptyText.title,
                systemImage: emptyText.systemImage,
                description: emptyText.description,
                refresh: refresh
            )
        case .content:
            content
        }
    }

    private var content: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if presentation.showsLoadNewer {
                    LoadNewerItemsRow(isLoading: presentation.isLoadingNewer, action: loadNewer)
                    Divider()
                }

                ForEach(timelineState.edges, id: edgeID) { edge in
                    // One view per row keeps the scroll target aligned with the post.
                    VStack(spacing: 0) {
                        PostView(
                            post: post(edge),
                            timelineSharer: sharer(edge),
                            timelineAdded: added(edge),
                            showAuthor: true,
                            enableSneakPeek: true,
                            contentRenderMode: .lightweightText
                        )
                        .padding()

                        Divider()
                    }
                    .onAppear {
                        if loadMoreTrigger.rowDidAppear(
                            rowID: edge[keyPath: edgeID],
                            lastRowID: lastEdgeID,
                            canLoadMore: timelineState.canLoadMore,
                            failedRequestKind: timelineState.failedRequestKind
                        ) {
                            loadMore()
                        }
                    }
                    .onDisappear {
                        loadMoreTrigger.rowDidDisappear(rowID: edge[keyPath: edgeID])
                    }
                }

                if presentation.isLoadingMore {
                    HStack {
                        Spacer()
                        ProgressView()
                        Spacer()
                    }
                    .padding()
                }

                if let errorMessage = presentation.inlineErrorMessage {
                    InlineLoadFailureView(message: errorMessage, retry: retry)
                }
            }
            .padding(.top, 8)
            .scrollTargetLayout()
            .frame(maxWidth: feedMaximumWidth ?? .infinity)
            .frame(maxWidth: .infinity)
        }
        .scrollPosition(id: $scrollPositionID)
        .safeAreaInset(edge: .top, spacing: 0) {
            if let message = presentation.topErrorMessage {
                RefreshErrorBanner(message: message, retry: retry)
            }
        }
        .onChange(of: timelineState.canLoadMore) { _, canLoadMore in
            if loadMoreTrigger.shouldAutoTriggerOnCanLoadMoreChange(
                lastRowID: lastEdgeID,
                canLoadMore: canLoadMore,
                failedRequestKind: timelineState.failedRequestKind
            ) {
                loadMore()
            }
        }
        .onChange(of: lastEdgeID) { _, newLastEdgeID in
            if loadMoreTrigger.shouldAutoTriggerOnCanLoadMoreChange(
                lastRowID: newLastEdgeID,
                canLoadMore: timelineState.canLoadMore,
                failedRequestKind: timelineState.failedRequestKind
            ) {
                loadMore()
            }
        }
        .refreshable {
            await refresh()
        }
    }
}
