import Foundation
@testable import HackersPub
import Testing

struct BookmarkFilterRequestCoordinatorTests {
    private struct TestBookmarkEdge: Equatable {
        let postID: String
        let cursor: String
    }

    @Test("SOC-2: selecting a new filter invalidates older, newer, and refresh tokens")
    func filterChangeInvalidatesEveryRequestKind() {
        var coordinator = BookmarkFilterRequestCoordinator(filterID: "all")
        let older = coordinator.begin(.older)
        let newer = coordinator.begin(.newer)
        let refresh = coordinator.begin(.refresh)

        coordinator.select(filterID: "articles")

        #expect(!coordinator.isCurrent(older))
        #expect(!coordinator.isCurrent(newer))
        #expect(!coordinator.isCurrent(refresh))
        let finishedOlder = coordinator.finish(older)
        let finishedNewer = coordinator.finish(newer)
        let finishedRefresh = coordinator.finish(refresh)
        #expect(!finishedOlder)
        #expect(!finishedNewer)
        #expect(!finishedRefresh)
    }

    @Test("SOC-2: A to B to A rejects stale responses even when every filter uses a different operation kind")
    func filterEpochRejectsABAReturns() {
        var coordinator = BookmarkFilterRequestCoordinator(filterID: "all")
        let originalAll = coordinator.begin(.older)

        coordinator.select(filterID: "articles")
        let articles = coordinator.begin(.newer)
        coordinator.select(filterID: "all")
        let currentAll = coordinator.begin(.refresh)

        #expect(!coordinator.isCurrent(originalAll))
        #expect(!coordinator.isCurrent(articles))
        #expect(coordinator.isCurrent(currentAll))
        let finishedCurrentAll = coordinator.finish(currentAll)
        #expect(finishedCurrentAll)
    }

    @Test("SOC-2: an ArticleEditor refresh owns the list lifecycle after superseding older pagination")
    func articleEditorRefreshPreventsStaleOlderCleanup() {
        var coordinator = BookmarkFilterRequestCoordinator(filterID: "notes")
        let older = coordinator.begin(.older)
        var activeListTask: BookmarkFilterRequestToken? = older
        var isLoading = true
        var hasLoadedInitial = false

        let articleEditorRefresh = coordinator.begin(.refresh)
        activeListTask = articleEditorRefresh

        let staleOlderFinished = coordinator.finish(older)
        if staleOlderFinished {
            activeListTask = nil
            isLoading = false
            hasLoadedInitial = true
        }

        #expect(!staleOlderFinished)
        #expect(!coordinator.isCurrent(older))
        #expect(coordinator.isCurrent(articleEditorRefresh))
        #expect(activeListTask == articleEditorRefresh)
        #expect(isLoading)
        #expect(!hasLoadedInitial)
    }

    @Test("SOC-2: every bookmark operation conflicts with the previous operation regardless of kind")
    func crossKindRequestsHaveSingleGlobalOwnership() {
        var coordinator = BookmarkFilterRequestCoordinator(filterID: "all")
        let initial = coordinator.begin(.initial)
        let newer = coordinator.begin(.newer)
        let older = coordinator.begin(.older)
        let refresh = coordinator.begin(.refresh)

        #expect(!coordinator.isCurrent(initial))
        #expect(!coordinator.isCurrent(newer))
        #expect(!coordinator.isCurrent(older))
        #expect(coordinator.isCurrent(refresh))
    }

    @Test("SOC-2: the filter token carries the selected filter and monotonically advances on picker changes")
    func filterTokenPreservesQueryFilterIdentity() {
        var coordinator = BookmarkFilterRequestCoordinator(filterID: "all")
        let all = coordinator.begin(.initial)
        coordinator.select(filterID: "articles")
        let articles = coordinator.begin(.initial)

        #expect(all.filterID == "all")
        #expect(articles.filterID == "articles")
        #expect(articles.epoch > all.epoch)
    }

    @Test("SOC-8/POST-11: content removal fences an active request without changing its filter")
    func contentRemovalInvalidatesActiveRequestWhileRetainingFilter() {
        var coordinator = BookmarkFilterRequestCoordinator(filterID: "all")
        let staleRequest = coordinator.begin(.older)

        coordinator.invalidateActiveRequests()

        #expect(coordinator.selectedFilterID == "all")
        #expect(!coordinator.isCurrent(staleRequest))
        let finishedStaleRequest = coordinator.finish(staleRequest)
        #expect(!finishedStaleRequest)

        let replacement = coordinator.begin(.refresh)
        #expect(replacement.filterID == "all")
        #expect(replacement.epoch > staleRequest.epoch)
        #expect(coordinator.isCurrent(replacement))
    }

    @Test("FUN-13: initial GraphQL failure with missing connection keeps hasLoadedInitial false and records error")
    func initialGraphQLErrorWithNilConnectionLeavesInitialLoadIncomplete() {
        var state = BookmarkFeedResponseState<TestBookmarkEdge>()

        BookmarkFeedResponsePolicy.applyListResponse(
            connection: nil,
            graphQLErrorMessages: ["   ", "Bookmarks unavailable"],
            reset: true,
            requestKind: .initial,
            to: &state,
            id: \.postID,
            fallbackErrorMessage: "Unknown error"
        )

        #expect(!state.hasLoadedInitial)
        #expect(state.edges.isEmpty)
        #expect(state.errorMessage == "Bookmarks unavailable")
        #expect(state.failedRequestKind == .initial)
        #expect(!state.hasNextPage)
        #expect(state.startCursor == nil)
        #expect(state.endCursor == nil)
    }

    @Test("FUN-13: nil connection without non-empty GraphQL messages falls back to unknown error and preserves loaded state")
    func refreshGraphQLErrorWithNilConnectionPreservesExistingFeed() {
        let existing = [
            TestBookmarkEdge(postID: "post-1", cursor: "cursor-1"),
            TestBookmarkEdge(postID: "post-2", cursor: "cursor-2")
        ]
        var state = BookmarkFeedResponseState(
            edges: existing,
            hasLoadedInitial: true,
            errorMessage: nil,
            failedRequestKind: nil,
            hasPreviousPage: true,
            hasNextPage: true,
            startCursor: "cursor-1",
            endCursor: "cursor-2",
            pendingNewerCursor: "cursor-newer"
        )

        BookmarkFeedResponsePolicy.applyListResponse(
            connection: nil,
            graphQLErrorMessages: ["", "  "],
            reset: true,
            requestKind: .refresh,
            to: &state,
            id: \.postID,
            fallbackErrorMessage: "Unknown error"
        )

        #expect(state.edges == existing)
        #expect(state.hasLoadedInitial)
        #expect(state.hasPreviousPage)
        #expect(state.hasNextPage)
        #expect(state.startCursor == "cursor-1")
        #expect(state.endCursor == "cursor-2")
        #expect(state.pendingNewerCursor == "cursor-newer")
        #expect(state.errorMessage == "Unknown error")
        #expect(state.failedRequestKind == .refresh)
    }

    @Test("FUN-13: partial GraphQL error on reset keeps existing edges when incoming is empty and warns on usable data")
    func partialGraphQLErrorOnResetAppliesNonDestructively() {
        let existing = [TestBookmarkEdge(postID: "post-1", cursor: "cursor-1")]
        var state = BookmarkFeedResponseState(
            edges: existing,
            hasLoadedInitial: true,
            errorMessage: nil,
            failedRequestKind: nil,
            hasPreviousPage: true,
            hasNextPage: true,
            startCursor: "cursor-1",
            endCursor: "cursor-1",
            pendingNewerCursor: "cursor-newer"
        )

        BookmarkFeedResponsePolicy.applyListResponse(
            connection: BookmarkFeedConnectionSnapshot(
                edges: [],
                pageInfo: BookmarkFeedPageInfo(
                    hasPreviousPage: false,
                    hasNextPage: false,
                    startCursor: nil,
                    endCursor: nil
                )
            ),
            graphQLErrorMessages: ["Partial refresh error"],
            reset: true,
            requestKind: .refresh,
            to: &state,
            id: \.postID,
            fallbackErrorMessage: "Unknown error"
        )

        #expect(state.edges == existing)
        #expect(state.hasPreviousPage)
        #expect(state.hasNextPage)
        #expect(state.startCursor == "cursor-1")
        #expect(state.endCursor == "cursor-1")
        #expect(state.pendingNewerCursor == "cursor-newer")
        #expect(state.errorMessage == "Partial refresh error")
        #expect(state.failedRequestKind == .refresh)

        var freshState = BookmarkFeedResponseState<TestBookmarkEdge>()
        let incoming = [TestBookmarkEdge(postID: "post-9", cursor: "cursor-9")]
        BookmarkFeedResponsePolicy.applyListResponse(
            connection: BookmarkFeedConnectionSnapshot(
                edges: incoming,
                pageInfo: BookmarkFeedPageInfo(
                    hasPreviousPage: false,
                    hasNextPage: true,
                    startCursor: "cursor-9",
                    endCursor: "cursor-9"
                )
            ),
            graphQLErrorMessages: ["Partial warning"],
            reset: true,
            requestKind: .initial,
            to: &freshState,
            id: \.postID,
            fallbackErrorMessage: "Unknown error"
        )

        #expect(freshState.edges == incoming)
        #expect(freshState.hasLoadedInitial)
        #expect(freshState.hasNextPage)
        #expect(freshState.startCursor == "cursor-9")
        #expect(freshState.endCursor == "cursor-9")
        #expect(freshState.errorMessage == "Partial warning")
        #expect(freshState.failedRequestKind == .initial)
    }

    @Test("FUN-13: initial empty response with GraphQL error leaves hasLoadedInitial false while clean empty succeeds")
    func initialEmptyResponseDistinguishesErrorFromGenuineEmpty() {
        var errorState = BookmarkFeedResponseState<TestBookmarkEdge>()
        BookmarkFeedResponsePolicy.applyListResponse(
            connection: BookmarkFeedConnectionSnapshot(
                edges: [],
                pageInfo: BookmarkFeedPageInfo(
                    hasPreviousPage: false,
                    hasNextPage: false,
                    startCursor: nil,
                    endCursor: nil
                )
            ),
            graphQLErrorMessages: ["Backend timeout"],
            reset: true,
            requestKind: .initial,
            to: &errorState,
            id: \.postID,
            fallbackErrorMessage: "Unknown error"
        )

        #expect(!errorState.hasLoadedInitial)
        #expect(errorState.errorMessage == "Backend timeout")
        #expect(errorState.failedRequestKind == .initial)

        var cleanEmptyState = BookmarkFeedResponseState<TestBookmarkEdge>()
        BookmarkFeedResponsePolicy.applyListResponse(
            connection: BookmarkFeedConnectionSnapshot(
                edges: [],
                pageInfo: BookmarkFeedPageInfo(
                    hasPreviousPage: false,
                    hasNextPage: false,
                    startCursor: nil,
                    endCursor: nil
                )
            ),
            graphQLErrorMessages: [],
            reset: true,
            requestKind: .initial,
            to: &cleanEmptyState,
            id: \.postID,
            fallbackErrorMessage: "Unknown error"
        )

        #expect(cleanEmptyState.hasLoadedInitial)
        #expect(cleanEmptyState.edges.isEmpty)
        #expect(cleanEmptyState.errorMessage == nil)
        #expect(cleanEmptyState.failedRequestKind == nil)
    }

    @Test("FUN-13: newer request GraphQL error preserves state and surfaces error with newer retry kind")
    func newerRequestGraphQLErrorPreservesStateAndSurfacesWarning() {
        let existing = [TestBookmarkEdge(postID: "post-2", cursor: "cursor-2")]
        var state = BookmarkFeedResponseState(
            edges: existing,
            hasLoadedInitial: true,
            errorMessage: nil,
            failedRequestKind: nil,
            hasPreviousPage: true,
            hasNextPage: true,
            startCursor: "cursor-2",
            endCursor: "cursor-2",
            pendingNewerCursor: "cursor-newer"
        )

        BookmarkFeedResponsePolicy.applyNewerResponse(
            connection: nil,
            graphQLErrorMessages: ["Newer fetch failed"],
            to: &state,
            id: \.postID,
            cursor: \.cursor,
            fallbackErrorMessage: "Unknown error"
        )

        #expect(state.edges == existing)
        #expect(state.hasPreviousPage)
        #expect(state.pendingNewerCursor == "cursor-newer")
        #expect(state.startCursor == "cursor-2")
        #expect(state.endCursor == "cursor-2")
        #expect(state.errorMessage == "Newer fetch failed")
        #expect(state.failedRequestKind == .newer)

        let newerEdge = TestBookmarkEdge(postID: "post-1", cursor: "cursor-1")
        BookmarkFeedResponsePolicy.applyNewerResponse(
            connection: BookmarkFeedConnectionSnapshot(
                edges: [newerEdge],
                pageInfo: BookmarkFeedPageInfo(
                    hasPreviousPage: true,
                    hasNextPage: false,
                    startCursor: "cursor-1",
                    endCursor: "cursor-1"
                )
            ),
            graphQLErrorMessages: ["Partial newer warning"],
            to: &state,
            id: \.postID,
            cursor: \.cursor,
            fallbackErrorMessage: "Unknown error"
        )

        #expect(state.edges == [newerEdge] + existing)
        #expect(state.startCursor == "cursor-1")
        #expect(state.pendingNewerCursor == "cursor-1")
        #expect(state.hasPreviousPage)
        #expect(state.errorMessage == "Partial newer warning")
        #expect(state.failedRequestKind == .newer)
    }

    @Test("FUN-13: retry action dispatches resetRefresh, loadOlder, and loadNewer with cursor fallback")
    func retryActionDispatchesByFailedRequestKind() {
        #expect(
            BookmarkFeedResponsePolicy.retryAction(for: .initial, startCursor: "cursor-1") == .resetRefresh
        )
        #expect(
            BookmarkFeedResponsePolicy.retryAction(for: .refresh, startCursor: "cursor-1") == .resetRefresh
        )
        #expect(
            BookmarkFeedResponsePolicy.retryAction(for: nil, startCursor: "cursor-1") == .resetRefresh
        )
        #expect(
            BookmarkFeedResponsePolicy.retryAction(
                for: .older,
                startCursor: "cursor-1",
                olderRetryCursor: "cursor-failed"
            ) == .loadOlder(after: "cursor-failed")
        )
        #expect(
            BookmarkFeedResponsePolicy.retryAction(for: .older, startCursor: "cursor-1") == .resetRefresh
        )
        #expect(
            BookmarkFeedResponsePolicy.retryAction(for: .newer, startCursor: "cursor-1") == .loadNewer
        )
        #expect(
            BookmarkFeedResponsePolicy.retryAction(for: .newer, startCursor: nil) == .resetRefresh
        )
        #expect(
            BookmarkFeedResponsePolicy.retryAction(
                for: .newer,
                startCursor: nil,
                pendingNewerCursor: "cursor-newer"
            ) == .loadNewer
        )
    }

    @Test("FUN-13: URLError.cancelled and CancellationError are treated as cancellations")
    func cancellationErrorDetectionIncludesURLErrorCancelled() {
        #expect(BookmarkFeedResponsePolicy.isCancellationError(CancellationError()))
        #expect(BookmarkFeedResponsePolicy.isCancellationError(URLError(.cancelled)))
        #expect(
            BookmarkFeedResponsePolicy.isCancellationError(
                NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled)
            )
        )
        #expect(!BookmarkFeedResponsePolicy.isCancellationError(URLError(.timedOut)))
        #expect(!BookmarkFeedResponsePolicy.isCancellationError(URLError(.notConnectedToInternet)))
    }

    @Test("F5: a terminal partial older page keeps its request cursor so Retry replays it with deduplication")
    func terminalPartialOlderPageRetryReplaysFailedCursor() {
        var state = establishedState()

        BookmarkFeedResponsePolicy.applyListResponse(
            connection: snapshot(
                [TestBookmarkEdge(postID: "post-3", cursor: "cursor-3")],
                hasNextPage: false,
                endCursor: "cursor-3"
            ),
            graphQLErrorMessages: ["Partial older error"],
            reset: false,
            requestKind: .older,
            requestCursor: "cursor-2",
            to: &state,
            id: \.postID
        )

        #expect(state.edges.map(\.postID) == ["post-1", "post-2", "post-3"])
        #expect(!state.hasNextPage)
        #expect(state.failedRequestKind == .older)
        #expect(state.olderRetryCursor == "cursor-2")
        let action = BookmarkFeedResponsePolicy.retryAction(
            for: state.failedRequestKind,
            startCursor: state.startCursor,
            pendingNewerCursor: state.pendingNewerCursor,
            olderRetryCursor: state.olderRetryCursor
        )
        #expect(action == .loadOlder(after: "cursor-2"))

        // Replaying the failed cursor returns the full page; rows the partial
        // page already appended are deduplicated by identity.
        BookmarkFeedResponsePolicy.applyListResponse(
            connection: snapshot(
                [
                    TestBookmarkEdge(postID: "post-3", cursor: "cursor-3"),
                    TestBookmarkEdge(postID: "post-4", cursor: "cursor-4")
                ],
                hasNextPage: true,
                endCursor: "cursor-4"
            ),
            graphQLErrorMessages: [],
            reset: false,
            requestKind: .older,
            requestCursor: "cursor-2",
            to: &state,
            id: \.postID
        )

        #expect(state.edges.map(\.postID) == ["post-1", "post-2", "post-3", "post-4"])
        #expect(state.hasNextPage)
        #expect(state.endCursor == "cursor-4")
        #expect(state.errorMessage == nil)
        #expect(state.failedRequestKind == nil)
        #expect(state.olderRetryCursor == nil)
    }

    @Test("F5: a nonterminal partial older page retries the failed cursor, not the advanced one")
    func nonterminalPartialOlderPageRetryUsesFailedCursor() {
        var state = establishedState()

        BookmarkFeedResponsePolicy.applyListResponse(
            connection: snapshot(
                [TestBookmarkEdge(postID: "post-3", cursor: "cursor-3")],
                hasNextPage: true,
                endCursor: "cursor-3"
            ),
            graphQLErrorMessages: ["Partial older error"],
            reset: false,
            requestKind: .older,
            requestCursor: "cursor-2",
            to: &state,
            id: \.postID
        )

        #expect(state.endCursor == "cursor-3")
        #expect(
            BookmarkFeedResponsePolicy.retryAction(
                for: state.failedRequestKind,
                startCursor: state.startCursor,
                olderRetryCursor: state.olderRetryCursor
            ) == .loadOlder(after: "cursor-2")
        )

        // A missing older page (nil connection) also records its cursor.
        var failedState = establishedState()
        BookmarkFeedResponsePolicy.applyListResponse(
            connection: nil,
            graphQLErrorMessages: ["Older unavailable"],
            reset: false,
            requestKind: .older,
            requestCursor: "cursor-2",
            to: &failedState,
            id: \.postID
        )
        #expect(failedState.olderRetryCursor == "cursor-2")
        #expect(failedState.edges == establishedState().edges)
    }

    @Test("F19: a partial reset merges usable rows and keeps the established cursors and extent")
    func partialResetWithUsableRowsMergesWithoutReplacing() {
        var state = establishedState()

        BookmarkFeedResponsePolicy.applyListResponse(
            connection: snapshot(
                [
                    TestBookmarkEdge(postID: "post-0", cursor: "cursor-0"),
                    TestBookmarkEdge(postID: "post-2", cursor: "cursor-2-fresh")
                ],
                hasNextPage: false,
                startCursor: "cursor-0",
                endCursor: "cursor-2-fresh"
            ),
            graphQLErrorMessages: ["Partial refresh error"],
            reset: true,
            requestKind: .refresh,
            to: &state,
            id: \.postID
        )

        #expect(state.edges == [
            TestBookmarkEdge(postID: "post-0", cursor: "cursor-0"),
            TestBookmarkEdge(postID: "post-1", cursor: "cursor-1"),
            TestBookmarkEdge(postID: "post-2", cursor: "cursor-2-fresh")
        ])
        #expect(state.startCursor == "cursor-1")
        #expect(state.endCursor == "cursor-2")
        #expect(state.hasNextPage)
        #expect(state.hasPreviousPage)
        #expect(state.pendingNewerCursor == "cursor-newer")
        #expect(state.hasLoadedInitial)
        #expect(state.errorMessage == "Partial refresh error")
        #expect(state.failedRequestKind == .refresh)

        // An authoritative reset (no errors) still replaces rows and cursors.
        var authoritative = establishedState()
        BookmarkFeedResponsePolicy.applyListResponse(
            connection: snapshot(
                [TestBookmarkEdge(postID: "post-0", cursor: "cursor-0")],
                hasNextPage: false,
                startCursor: "cursor-0",
                endCursor: "cursor-0"
            ),
            graphQLErrorMessages: [],
            reset: true,
            requestKind: .refresh,
            to: &authoritative,
            id: \.postID
        )
        #expect(authoritative.edges.map(\.postID) == ["post-0"])
        #expect(authoritative.startCursor == "cursor-0")
        #expect(authoritative.endCursor == "cursor-0")
        #expect(!authoritative.hasNextPage)
        #expect(!authoritative.hasPreviousPage)
        #expect(authoritative.pendingNewerCursor == nil)
        #expect(authoritative.failedRequestKind == nil)
    }

    private func establishedState() -> BookmarkFeedResponseState<TestBookmarkEdge> {
        BookmarkFeedResponseState(
            edges: [
                TestBookmarkEdge(postID: "post-1", cursor: "cursor-1"),
                TestBookmarkEdge(postID: "post-2", cursor: "cursor-2")
            ],
            hasLoadedInitial: true,
            errorMessage: nil,
            failedRequestKind: nil,
            hasPreviousPage: true,
            hasNextPage: true,
            startCursor: "cursor-1",
            endCursor: "cursor-2",
            pendingNewerCursor: "cursor-newer"
        )
    }

    private func snapshot(
        _ edges: [TestBookmarkEdge],
        hasNextPage: Bool,
        startCursor: String? = nil,
        endCursor: String?
    ) -> BookmarkFeedConnectionSnapshot<TestBookmarkEdge> {
        BookmarkFeedConnectionSnapshot(
            edges: edges,
            pageInfo: BookmarkFeedPageInfo(
                hasPreviousPage: false,
                hasNextPage: hasNextPage,
                startCursor: startCursor ?? edges.first?.cursor,
                endCursor: endCursor
            )
        )
    }
}
