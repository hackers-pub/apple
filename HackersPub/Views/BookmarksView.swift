@preconcurrency import Apollo
import Foundation
import SwiftUI

struct BookmarkFeedPageInfo: Equatable, Sendable {
    let hasPreviousPage: Bool
    let hasNextPage: Bool
    let startCursor: String?
    let endCursor: String?
}

struct BookmarkFeedConnectionSnapshot<Edge> {
    let edges: [Edge]
    let pageInfo: BookmarkFeedPageInfo
}

extension BookmarkFeedConnectionSnapshot: Equatable where Edge: Equatable {}
extension BookmarkFeedConnectionSnapshot: Sendable where Edge: Sendable {}

enum BookmarkFeedRetryAction: Equatable, Sendable {
    case resetRefresh
    /// Replays the older page that failed, starting from the exact cursor the
    /// failed request used rather than any cursor a partial page advanced to.
    case loadOlder(after: String)
    case loadNewer
}

struct BookmarkFeedNewerMergeOutcome<Edge> {
    let previousEdges: [Edge]
    let mergedEdges: [Edge]
    let pendingNewerCursor: String?
    let hasPreviousPage: Bool
    let scrollAnchorAction: BookmarkFeedNewerPageScrollAnchorAction
}

extension BookmarkFeedNewerMergeOutcome: Equatable where Edge: Equatable {}
extension BookmarkFeedNewerMergeOutcome: Sendable where Edge: Sendable {}

struct BookmarkFeedResponseState<Edge> {
    var edges: [Edge] = []
    var hasLoadedInitial = false
    var errorMessage: String?
    var failedRequestKind: BookmarkFilterRequestKind?
    var hasPreviousPage = false
    var hasNextPage = false
    var startCursor: String?
    var endCursor: String?
    var pendingNewerCursor: String?
    /// The `after` cursor of the most recent failed older-page request. Retry
    /// replays this cursor; identity deduplication absorbs rows a partial page
    /// already appended.
    var olderRetryCursor: String?
}

extension BookmarkFeedResponseState: Equatable where Edge: Equatable {}
extension BookmarkFeedResponseState: Sendable where Edge: Sendable {}

enum BookmarkFeedResponsePolicy {
    static var unknownErrorMessage: String {
        NSLocalizedString("common.error.unknown", comment: "Unknown error")
    }

    static func graphQLErrorMessages(_ errors: [GraphQLError]?) -> [String?] {
        errors?.map(\.message) ?? []
    }

    static func firstErrorMessage(
        from messages: [String?],
        fallback: String = unknownErrorMessage
    ) -> String {
        let firstNonEmpty = messages
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
        return firstNonEmpty ?? fallback
    }

    static func isCancellationError(_ error: Error) -> Bool {
        if error is CancellationError {
            return true
        }
        if let urlError = error as? URLError, urlError.code == .cancelled {
            return true
        }
        let nsError = error as NSError
        return nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled
    }

    static func retryAction(
        for failedRequestKind: BookmarkFilterRequestKind?,
        startCursor: String?,
        pendingNewerCursor: String? = nil,
        olderRetryCursor: String? = nil
    ) -> BookmarkFeedRetryAction {
        switch failedRequestKind {
        case .initial, .refresh, nil:
            return .resetRefresh
        case .older:
            guard let olderRetryCursor else { return .resetRefresh }
            return .loadOlder(after: olderRetryCursor)
        case .newer:
            return (pendingNewerCursor ?? startCursor) != nil ? .loadNewer : .resetRefresh
        }
    }

    static func applyListResponse<Edge>(
        connection: BookmarkFeedConnectionSnapshot<Edge>?,
        graphQLErrorMessages: [String?],
        reset: Bool,
        requestKind: BookmarkFilterRequestKind,
        requestCursor: String? = nil,
        to state: inout BookmarkFeedResponseState<Edge>,
        id: (Edge) -> String,
        fallbackErrorMessage: String = unknownErrorMessage
    ) {
        let hasGraphQLErrors = !graphQLErrorMessages.isEmpty
        let resolvedErrorMessage = hasGraphQLErrors
            ? firstErrorMessage(from: graphQLErrorMessages, fallback: fallbackErrorMessage)
            : nil

        guard let connection else {
            state.errorMessage = resolvedErrorMessage ?? fallbackErrorMessage
            state.failedRequestKind = requestKind
            state.olderRetryCursor = reset ? nil : requestCursor
            return
        }

        let incoming = connection.edges

        if reset {
            if hasGraphQLErrors && !incoming.isEmpty && state.hasLoadedInitial {
                // A partial reset is not authoritative: merge its usable rows
                // into the established feed and keep the established cursors
                // and extent so rows beyond this page survive.
                state.edges = mergedPartialResetEdges(
                    BookmarkFeedIdentity.normalizedPage(incoming, id: id).items,
                    into: state.edges,
                    id: id
                )
                if state.startCursor == nil {
                    state.startCursor = connection.pageInfo.startCursor
                }
                if state.endCursor == nil {
                    state.endCursor = connection.pageInfo.endCursor
                    state.hasNextPage = connection.pageInfo.hasNextPage
                }
            } else if !(hasGraphQLErrors && incoming.isEmpty) {
                state.edges = BookmarkFeedIdentity.normalizedPage(incoming, id: id).items
                state.hasPreviousPage = false
                state.pendingNewerCursor = nil
                state.startCursor = connection.pageInfo.startCursor
                state.hasNextPage = connection.pageInfo.hasNextPage
                state.endCursor = connection.pageInfo.endCursor
                state.hasLoadedInitial = true
            }
        } else {
            if !(hasGraphQLErrors && incoming.isEmpty) {
                let newEdges = BookmarkFeedIdentity.itemsExcludingKnownIDs(
                    incoming,
                    knownIDs: Set(state.edges.map(id)),
                    id: id
                )
                state.edges.append(contentsOf: newEdges)
                state.hasNextPage = connection.pageInfo.hasNextPage
                state.endCursor = connection.pageInfo.endCursor
                if state.startCursor == nil {
                    state.startCursor = connection.pageInfo.startCursor
                }
            }
        }

        if let resolvedErrorMessage {
            state.errorMessage = resolvedErrorMessage
            state.failedRequestKind = requestKind
            state.olderRetryCursor = reset ? nil : requestCursor
        } else {
            state.errorMessage = nil
            state.failedRequestKind = nil
            state.olderRetryCursor = nil
        }
    }

    /// Upserts a partial first page into an established feed. Known rows are
    /// refreshed in place; unknown rows are inserted after the preceding row of
    /// the incoming page, or at the top when no known row precedes them.
    static func mergedPartialResetEdges<Edge>(
        _ incoming: [Edge],
        into existing: [Edge],
        id: (Edge) -> String
    ) -> [Edge] {
        var merged = existing
        var insertionIndex = 0
        for edge in incoming {
            let edgeID = id(edge)
            if let knownIndex = merged.firstIndex(where: { id($0) == edgeID }) {
                merged[knownIndex] = edge
                insertionIndex = knownIndex + 1
            } else {
                merged.insert(edge, at: insertionIndex)
                insertionIndex += 1
            }
        }
        return merged
    }

    @discardableResult
    static func applyNewerResponse<Edge>(
        connection: BookmarkFeedConnectionSnapshot<Edge>?,
        graphQLErrorMessages: [String?],
        to state: inout BookmarkFeedResponseState<Edge>,
        id: (Edge) -> String,
        cursor: (Edge) -> String,
        fallbackErrorMessage: String = unknownErrorMessage
    ) -> BookmarkFeedNewerMergeOutcome<Edge>? {
        let hasGraphQLErrors = !graphQLErrorMessages.isEmpty
        let resolvedErrorMessage = hasGraphQLErrors
            ? firstErrorMessage(from: graphQLErrorMessages, fallback: fallbackErrorMessage)
            : nil

        guard let connection else {
            state.errorMessage = resolvedErrorMessage ?? fallbackErrorMessage
            state.failedRequestKind = .newer
            state.olderRetryCursor = nil
            return nil
        }

        var mergeOutcome: BookmarkFeedNewerMergeOutcome<Edge>?
        let incoming = connection.edges
        if !(hasGraphQLErrors && incoming.isEmpty) {
            let previousEdges = state.edges
            if incoming.isEmpty {
                state.pendingNewerCursor = nil
                state.hasPreviousPage = false
            } else {
                let newEdges = BookmarkFeedIdentity.itemsExcludingKnownIDs(
                    incoming,
                    knownIDs: Set(previousEdges.map(id)),
                    id: id
                )
                let mergedEdges = newEdges + previousEdges
                let nextCursor = connection.pageInfo.startCursor
                let hasMoreNewer = connection.pageInfo.hasPreviousPage
                let pendingCursor = hasMoreNewer ? nextCursor : nil
                let hasPrevious = hasMoreNewer && nextCursor != nil
                let scrollAnchorAction: BookmarkFeedNewerPageScrollAnchorAction =
                    mergedEdges.count > previousEdges.count ? .restore : .reset
                mergeOutcome = BookmarkFeedNewerMergeOutcome(
                    previousEdges: previousEdges,
                    mergedEdges: mergedEdges,
                    pendingNewerCursor: pendingCursor,
                    hasPreviousPage: hasPrevious,
                    scrollAnchorAction: scrollAnchorAction
                )
                state.edges = mergedEdges
                state.pendingNewerCursor = pendingCursor
                state.hasPreviousPage = hasPrevious
            }

            if let newStartCursor = state.edges.first.map(cursor) {
                state.startCursor = newStartCursor
            }
            if state.endCursor == nil {
                state.endCursor = connection.pageInfo.endCursor
            }
        }

        if let resolvedErrorMessage {
            state.errorMessage = resolvedErrorMessage
            state.failedRequestKind = .newer
        } else {
            state.errorMessage = nil
            state.failedRequestKind = nil
        }
        state.olderRetryCursor = nil

        return mergeOutcome
    }
}

struct BookmarksView: View {
    @Binding var showingComposeView: Bool
    @State private var selectedFilter: BookmarkFilter = .all
    @State private var edges: [HackersPub.BookmarksQuery.Data.Bookmarks.Edge] = []
    @State private var isLoading = false
    @State private var hasLoadedInitial = false
    @State private var errorMessage: String?
    @State private var failedRequestKind: BookmarkFilterRequestKind?
    @State private var hasPreviousPage = false
    @State private var hasNextPage = false
    @State private var startCursor: String?
    @State private var endCursor: String?
    @State private var pendingNewerCursor: String?
    @State private var olderRetryCursor: String?
    @State private var requestCoordinator = BookmarkFilterRequestCoordinator(filterID: BookmarkFilter.all.id)
    @State private var listRequestTask: Task<Void, Never>?
    @State private var listRequestToken: BookmarkFilterRequestToken?
    @State private var newerRequestTask: Task<Void, Never>?
    @State private var newerRequestToken: BookmarkFilterRequestToken?
    @State private var scrollViewport = FeedViewportSnapshot<String>()
    @State private var scrollAnchorPolicy = FeedScrollAnchorPolicy<String>()
    @State private var scrollRestoreRequest: FeedScrollAnchorPolicy<String>.Restoration?
    @State private var showingSettings = false
    @State private var showingArticleEditor = false
    @State private var showingArticleDrafts = false
    @Environment(NavigationCoordinator.self) private var navigationCoordinator

    init(showingComposeView: Binding<Bool> = .constant(false)) {
        _showingComposeView = showingComposeView
    }

    var body: some View {
        Group {
            if isLoading && edges.isEmpty {
                ProgressView()
            } else if let errorMessage, edges.isEmpty {
                VStack(spacing: 12) {
                    ContentUnavailableView(
                        NSLocalizedString("error.loadFailed.title", comment: "Load failure title"),
                        systemImage: "exclamationmark.triangle",
                        description: Text(errorMessage)
                    )

                    Button(NSLocalizedString("common.retry", comment: "Retry button")) {
                        startListRequest(reset: true, cachePolicy: .networkOnly)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding()
            } else if hasLoadedInitial && edges.isEmpty {
                ContentUnavailableView(
                    NSLocalizedString("bookmarks.empty.title", comment: "No bookmarks title"),
                    systemImage: "bookmark",
                    description: Text(NSLocalizedString("bookmarks.empty.description", comment: "Bookmarks empty"))
                )
            } else {
                BookmarkFeedContent(
                    edges: edges,
                    isLoading: isLoading,
                    hasPreviousPage: hasPreviousPage,
                    errorMessage: errorMessage,
                    loadNewer: loadNewerBookmarks,
                    loadMore: loadMore,
                    refresh: refreshBookmarks,
                    retry: retryFailedRequest,
                    onBookmarkChanged: handleBookmarkChange,
                    shouldLoadMore: { shouldLoadMore(afterAppearing: $0) },
                    scrollViewport: $scrollViewport,
                    scrollRestoreRequest: $scrollRestoreRequest
                )
            }
        }
        .navigationTitle(NSLocalizedString("bookmarks.title", comment: "Bookmarks navigation title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            NotificationsCompanionToolbarItem()

            BookmarkNavigationToolbar(
                showingComposeView: $showingComposeView,
                selectedFilter: $selectedFilter,
                showingSettings: $showingSettings,
                showingArticleEditor: $showingArticleEditor,
                showingArticleDrafts: $showingArticleDrafts
            )
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showingArticleEditor) {
            ArticleEditorView {
                showingArticleEditor = false
                startListRequest(reset: true, cachePolicy: .networkOnly)
            }
        }
        .sheet(isPresented: $showingArticleDrafts) {
            ArticleDraftListView()
        }
        .navigationDestination(for: NavigationDestination.self) { destination in
            switch destination {
            case let .profile(handle):
                ActorProfileViewWrapper(handle: handle)
            case let .post(id):
                PostDetailView(postId: id)
            case let .newsStory(id):
                NewsStoryDetailView(storyId: id)
            }
        }
        .task {
            guard !hasLoadedInitial else { return }
            startListRequest(reset: true, cachePolicy: .networkFirst)
        }
        .onChange(of: selectedFilter) {
            handleFilterChange()
        }
        .onReceive(NotificationCenter.default.publisher(for: .postContentDidChange)) { notification in
            handlePostContentNotification(notification)
        }
    }
}

private extension BookmarksView {
    func reset() {
        listRequestTask?.cancel()
        newerRequestTask?.cancel()
        listRequestTask = nil
        listRequestToken = nil
        newerRequestTask = nil
        newerRequestToken = nil
        requestCoordinator.select(filterID: selectedFilter.id)
        edges = []
        isLoading = false
        hasLoadedInitial = false
        hasPreviousPage = false
        hasNextPage = false
        startCursor = nil
        endCursor = nil
        pendingNewerCursor = nil
        errorMessage = nil
        failedRequestKind = nil
        olderRetryCursor = nil
        scrollViewport = FeedViewportSnapshot()
        scrollRestoreRequest = nil
        scrollAnchorPolicy.reset()
    }

    private func handleFilterChange() {
        reset()
        startListRequest(reset: true, cachePolicy: .networkOnly)
    }

    private func loadMore() async {
        guard hasNextPage, endCursor != nil else { return }
        await startListRequest(reset: false, cachePolicy: .networkFirst).value
    }

    private func retryFailedRequest() async {
        switch BookmarkFeedResponsePolicy.retryAction(
            for: failedRequestKind,
            startCursor: startCursor,
            pendingNewerCursor: pendingNewerCursor,
            olderRetryCursor: olderRetryCursor
        ) {
        case .resetRefresh:
            await startListRequest(reset: true, cachePolicy: .networkOnly).value
        case let .loadOlder(cursor):
            await startListRequest(
                reset: false,
                cachePolicy: .networkOnly,
                olderCursor: cursor
            ).value
        case .loadNewer:
            await loadNewerBookmarks()
        }
    }

    private func refreshBookmarks() async {
        guard !isLoading else { return }
        if edges.isEmpty || startCursor == nil {
            await startListRequest(reset: true, cachePolicy: .networkOnly).value
            return
        }
        if let task = startNewerRequest() {
            await task.value
        }
    }

    private func handleBookmarkChange(postID: String, isBookmarked: Bool) {
        applyPostContentAction(
            BookmarkFeedIntegration.action(postID: postID, isBookmarked: isBookmarked, edges: edges)
        )
    }

    private func applyPostContentAction(_ action: BookmarkFeedPostContentAction) {
        switch action {
        case .none:
            return
        case .authoritativeRefresh:
            invalidateActiveRequests()
            startListRequest(reset: true, cachePolicy: .networkOnly)
        case let .remove(nodeIDs):
            guard !nodeIDs.isEmpty else { return }
            invalidateActiveRequests()
            edges.removeAll { nodeIDs.contains($0.node.id) }
        }
    }

    private func invalidateActiveRequests() {
        requestCoordinator.invalidateActiveRequests()
        listRequestTask?.cancel()
        newerRequestTask?.cancel()
        listRequestTask = nil
        listRequestToken = nil
        newerRequestTask = nil
        newerRequestToken = nil
        isLoading = false
    }

    @MainActor
    private func handlePostContentNotification(_ notification: Notification) {
        guard let event = PostContentEventCenter.event(from: notification) else { return }
        applyPostContentAction(
            BookmarkFeedIntegration.action(
                for: event,
                edges: edges,
                eventGeneration: requestCoordinator.epoch,
                activeGeneration: requestCoordinator.epoch
            )
        )
    }

    private func shouldLoadMore(afterAppearing edge: HackersPub.BookmarksQuery.Data.Bookmarks.Edge) -> Bool {
        guard hasNextPage, !isLoading else { return false }
        return edge.node.id == edges.last?.node.id
    }

    @discardableResult
    private func startListRequest(
        reset: Bool,
        cachePolicy: CachePolicy.Query.SingleResponse,
        olderCursor: String? = nil
    ) -> Task<Void, Never> {
        listRequestTask?.cancel()
        newerRequestTask?.cancel()
        let filter = selectedFilter
        let kind: BookmarkFilterRequestKind = reset
            ? (hasLoadedInitial ? .refresh : .initial)
            : .older
        let token = requestCoordinator.begin(kind)
        listRequestToken = token
        newerRequestToken = nil
        isLoading = true
        errorMessage = nil
        failedRequestKind = nil
        olderRetryCursor = nil
        let requestCursor = reset ? nil : (olderCursor ?? endCursor)

        let task = Task { @MainActor in
            await performListRequest(
                reset: reset,
                requestCursor: requestCursor,
                cachePolicy: cachePolicy,
                filter: filter,
                token: token
            )
        }
        listRequestTask = task
        return task
    }

    private func performListRequest(
        reset: Bool,
        requestCursor: String?,
        cachePolicy: CachePolicy.Query.SingleResponse,
        filter: BookmarkFilter,
        token: BookmarkFilterRequestToken
    ) async {
        guard requestCoordinator.isCurrent(token) else { return }
        defer {
            if listRequestToken == token, requestCoordinator.finish(token) {
                isLoading = false
                listRequestTask = nil
                listRequestToken = nil
            }
        }

        let after: GraphQLNullable<String> = requestCursor.map { .some($0) } ?? nil

        do {
            let response = try await apolloClient.fetch(
                query: HackersPub.BookmarksQuery(
                    after: after,
                    before: nil,
                    first: 20,
                    last: nil,
                    postType: filter.postType
                ),
                cachePolicy: cachePolicy
            )

            guard requestCoordinator.isCurrent(token), !Task.isCancelled else {
                return
            }

            let connection = (response.data?.bookmarks).map { bookmarks in
                BookmarkFeedConnectionSnapshot(
                    edges: bookmarks.edges,
                    pageInfo: BookmarkFeedPageInfo(
                        hasPreviousPage: bookmarks.pageInfo.hasPreviousPage,
                        hasNextPage: bookmarks.pageInfo.hasNextPage,
                        startCursor: bookmarks.pageInfo.startCursor,
                        endCursor: bookmarks.pageInfo.endCursor
                    )
                )
            }

            withResponseState { state in
                BookmarkFeedResponsePolicy.applyListResponse(
                    connection: connection,
                    graphQLErrorMessages: BookmarkFeedResponsePolicy.graphQLErrorMessages(response.errors),
                    reset: reset,
                    requestKind: token.kind,
                    requestCursor: requestCursor,
                    to: &state,
                    id: { $0.node.id }
                )
            }
        } catch {
            if BookmarkFeedResponsePolicy.isCancellationError(error) {
                return
            }
            guard requestCoordinator.isCurrent(token), !Task.isCancelled else {
                return
            }
            errorMessage = error.localizedDescription
            failedRequestKind = token.kind
            olderRetryCursor = reset ? nil : requestCursor
        }
    }

    private func loadNewerBookmarks() async {
        guard !isLoading else { return }
        if let task = startNewerRequest() {
            await task.value
        }
    }

    private func startNewerRequest() -> Task<Void, Never>? {
        guard let cursor = pendingNewerCursor ?? startCursor else { return nil }
        listRequestTask?.cancel()
        newerRequestTask?.cancel()
        let filter = selectedFilter
        let token = requestCoordinator.begin(.newer)
        listRequestToken = nil
        newerRequestToken = token
        isLoading = true
        errorMessage = nil
        failedRequestKind = nil
        olderRetryCursor = nil

        let task = Task { @MainActor in
            await performNewerRequest(cursor: cursor, filter: filter, token: token)
        }
        newerRequestTask = task
        return task
    }

    private func performNewerRequest(
        cursor: String,
        filter: BookmarkFilter,
        token: BookmarkFilterRequestToken
    ) async {
        guard requestCoordinator.isCurrent(token) else { return }
        defer {
            if newerRequestToken == token, requestCoordinator.finish(token) {
                isLoading = false
                newerRequestTask = nil
                newerRequestToken = nil
            }
        }

        do {
            let response = try await apolloClient.fetch(
                query: HackersPub.BookmarksQuery(
                    after: nil,
                    before: .some(cursor),
                    first: nil,
                    last: 20,
                    postType: filter.postType
                ),
                cachePolicy: .networkOnly
            )
            guard requestCoordinator.isCurrent(token), !Task.isCancelled else {
                return
            }

            let connection = (response.data?.bookmarks).map { bookmarks in
                BookmarkFeedConnectionSnapshot(
                    edges: bookmarks.edges,
                    pageInfo: BookmarkFeedPageInfo(
                        hasPreviousPage: bookmarks.pageInfo.hasPreviousPage,
                        hasNextPage: bookmarks.pageInfo.hasNextPage,
                        startCursor: bookmarks.pageInfo.startCursor,
                        endCursor: bookmarks.pageInfo.endCursor
                    )
                )
            }

            var mergeOutcome: BookmarkFeedNewerMergeOutcome<BookmarkEdge>?
            withResponseState { state in
                mergeOutcome = BookmarkFeedResponsePolicy.applyNewerResponse(
                    connection: connection,
                    graphQLErrorMessages: BookmarkFeedResponsePolicy.graphQLErrorMessages(response.errors),
                    to: &state,
                    id: { $0.node.id },
                    cursor: { $0.cursor }
                )
            }
            if let mergeOutcome {
                let merge = BookmarkFeedNewerPageMerge(
                    edges: mergeOutcome.mergedEdges,
                    pendingNewerCursor: mergeOutcome.pendingNewerCursor,
                    hasPreviousPage: mergeOutcome.hasPreviousPage,
                    scrollAnchorAction: mergeOutcome.scrollAnchorAction
                )
                BookmarkFeedIntegration.applyScrollAnchorAction(
                    for: merge,
                    policy: &scrollAnchorPolicy,
                    restoration: &scrollRestoreRequest,
                    viewport: scrollViewport,
                    existing: mergeOutcome.previousEdges
                )
            }
        } catch {
            if BookmarkFeedResponsePolicy.isCancellationError(error) {
                return
            }
            guard requestCoordinator.isCurrent(token), !Task.isCancelled else {
                return
            }
            errorMessage = error.localizedDescription
            failedRequestKind = token.kind
        }
    }

    private func withResponseState(_ body: (inout BookmarkFeedResponseState<BookmarkEdge>) -> Void) {
        var state = BookmarkFeedResponseState(
            edges: edges,
            hasLoadedInitial: hasLoadedInitial,
            errorMessage: errorMessage,
            failedRequestKind: failedRequestKind,
            hasPreviousPage: hasPreviousPage,
            hasNextPage: hasNextPage,
            startCursor: startCursor,
            endCursor: endCursor,
            pendingNewerCursor: pendingNewerCursor,
            olderRetryCursor: olderRetryCursor
        )
        body(&state)
        edges = state.edges
        hasLoadedInitial = state.hasLoadedInitial
        errorMessage = state.errorMessage
        failedRequestKind = state.failedRequestKind
        hasPreviousPage = state.hasPreviousPage
        hasNextPage = state.hasNextPage
        startCursor = state.startCursor
        endCursor = state.endCursor
        pendingNewerCursor = state.pendingNewerCursor
        olderRetryCursor = state.olderRetryCursor
    }
}
