@testable import HackersPub
import Testing

// swiftlint:disable:next type_body_length
struct TimelineStateTests {
    @Test func cancellingInitialRequestReleasesLoadingAndReopensInitialGate() {
        var state = TimelineState<TimelineFixture>()
        let request = state.beginInitial()

        #expect(request != nil)
        #expect(state.isInitialLoading)
        #expect(!state.hasLoadedInitial)

        guard let request else { return }
        _ = state.finish(request, outcome: .cancelled)

        #expect(!state.isInitialLoading)
        #expect(state.shouldLoadInitial)
        #expect(state.errorMessage == nil)
    }

    @Test func newOwnerDiscardsStaleInitialRequestAndRejectsItsCompletion() throws {
        var state = TimelineState<TimelineFixture>()
        let staleRaw = state.beginInitial()
        let stale = try #require(staleRaw)

        state.discardStaleRequestForNewOwner()
        let staleFinished = state.finish(stale, outcome: .success)

        #expect(!state.isInitialLoading)
        #expect(state.shouldLoadInitial)
        #expect(!staleFinished)
        #expect(!state.hasLoadedInitial)
        let current = state.beginInitial()
        #expect(current != nil)
        #expect(current != stale)
    }

    /// Loads rows from a string like "a b c": the ID is also the cursor.
    private func loaded(_ ids: String) throws -> TimelineState<TimelineFixture> {
        var state = TimelineState<TimelineFixture>()
        let begun = state.beginInitial()
        let request = try #require(begun)
        state.replaceFirstPage(
            rows(ids),
            pageInfo: pageInfo(hasNextPage: true, startCursor: "start", endCursor: "loaded-end"),
            identifier: \.id,
            for: request
        )
        state.finish(request, outcome: .success)
        return state
    }

    /// "a@2" is row "a" with another cursor, as after another boost.
    private func rows(_ ids: String) -> [TimelineFixture] {
        ids.split(separator: " ").map { item in
            TimelineFixture(id: String(item.prefix(1)), title: String(item), cursor: String(item))
        }
    }

    @Test("BUG-15: a refreshed first page keeps the rows below it", arguments: [
        // New rows on top; everything loaded below the page stays.
        ("a b c d", "x a b", true, "x a b c d", "loaded-end"),
        // "b" was deleted on the server.
        ("a b c d", "x a c", true, "x a c d", "loaded-end"),
        // "d" was boosted again and moved up. Its old place is no anchor.
        ("a b c d", "d@2 a b", true, "d@2 a b c", "loaded-end"),
        // Only a moved row matches, so posts are missing between "y" and "a".
        ("a b c d", "b@2 x y", true, "b@2 x y", "page-end"),
        // Nothing connects the page to the loaded rows.
        ("a b", "x y", true, "x y", "page-end"),
        // The page is the whole feed.
        ("a b c", "a b", false, "a b", "page-end"),
        ("a b", "x a b c", true, "x a b c", "page-end")
    ])
    func mergeFirstPage(existing: String, page: String, hasNextPage: Bool, expected: String, endCursor: String) throws {
        var state = try loaded(existing)
        let begun = state.beginRefresh()
        let request = try #require(begun)
        let applied = state.mergeFirstPage(
            rows(page),
            pageInfo: pageInfo(hasNextPage: hasNextPage, startCursor: "page-start", endCursor: "page-end"),
            identifier: \.id,
            cursor: \.cursor,
            for: request
        )
        #expect(applied)
        #expect(state.edges.map(\.title).joined(separator: " ") == expected)
        #expect(state.endCursor == endCursor)
        #expect(state.hasNextPage == hasNextPage)
        #expect(state.startCursor == "page-start")
    }

    @Test func staleRequestCannotApplyOrFinishOverNewerGeneration() {
        var state = TimelineState<TimelineFixture>()
        let staleRequest = state.beginInitial()
        #expect(staleRequest != nil)

        guard let staleRequest else { return }
        _ = state.finish(staleRequest, outcome: .cancelled)

        let currentRequest = state.beginInitial()
        #expect(currentRequest != nil)
        guard let currentRequest else { return }

        let staleApplied = state.replaceFirstPage(
            [TimelineFixture(id: "stale", title: "stale", cursor: "stale")],
            pageInfo: pageInfo(),
            identifier: \.id,
            for: staleRequest
        )
        let staleFinished = state.finish(staleRequest, outcome: .success)

        #expect(!staleApplied)
        #expect(!staleFinished)
        #expect(state.isCurrent(currentRequest))
        #expect(state.isInitialLoading)
        #expect(state.edges.isEmpty)
    }

    @Test func newerAndOlderLoadingStatesRemainIndependent() {
        var state = TimelineState<TimelineFixture>()
        let initialRequest = state.beginInitial()
        #expect(initialRequest != nil)
        guard let initialRequest else { return }

        _ = state.replaceFirstPage(
            [TimelineFixture(id: "a", title: "A", cursor: "a")],
            pageInfo: pageInfo(hasNextPage: true),
            identifier: \.id,
            for: initialRequest
        )
        _ = state.finish(initialRequest, outcome: .success)

        let newerRequest = state.beginNewer()
        #expect(newerRequest == nil)

        let newerSetupRequest = state.beginRefresh()
        #expect(newerSetupRequest != nil)
        guard let newerSetupRequest else { return }

        _ = state.mergeNewerPage(
            [TimelineFixture(id: "new", title: "New", cursor: "new")],
            page: TimelineNewerPage(
                nextCursor: "newer-page",
                hasMoreNewer: true,
                fallbackEndCursor: "a"
            ),
            cursor: \.cursor,
            identifier: \.id,
            for: newerSetupRequest
        )
        _ = state.finish(newerSetupRequest, outcome: .success)

        let newerLoadingRequest = state.beginNewer()
        #expect(newerLoadingRequest != nil)
        #expect(state.isLoadingNewer)
        #expect(!state.isLoadingMore)

        guard let newerLoadingRequest else { return }
        _ = state.finish(newerLoadingRequest, outcome: .success)

        let olderLoadingRequest = state.beginMore()
        #expect(olderLoadingRequest != nil)
        #expect(!state.isLoadingNewer)
        #expect(state.isLoadingMore)
    }

    @Test func prependingMovesRebroadcastToNewestPositionWithoutCollapsingDistinctWrappers() {
        let existing = [
            TimelineFixture(id: "boost-1", title: "old boost", cursor: "old-boost"),
            TimelineFixture(id: "quote-1", title: "quote", cursor: "quote")
        ]
        let incoming = [
            TimelineFixture(id: "boost-1", title: "updated boost", cursor: "new-boost"),
            TimelineFixture(id: "boost-2", title: "second boost", cursor: "second-boost")
        ]

        let merged = TimelineMergePolicy.prepending(incoming, to: existing, identifier: \.id)

        #expect(merged.map(\.id) == ["boost-1", "boost-2", "quote-1"])
        #expect(merged.first?.title == "updated boost")
    }

    @Test func refreshingUsesFreshServerOrderForAnExistingRebroadcast() {
        let existing = [
            TimelineFixture(id: "quote-1", title: "quote", cursor: "quote"),
            TimelineFixture(id: "boost-1", title: "old boost", cursor: "old-boost")
        ]
        let incoming = [
            TimelineFixture(id: "boost-1", title: "fresh boost", cursor: "fresh-boost"),
            TimelineFixture(id: "wrapper-2", title: "wrapper", cursor: "wrapper")
        ]

        let merged = TimelineMergePolicy.refreshing(incoming, to: existing, identifier: \.id)

        #expect(merged.map(\.id) == ["boost-1", "wrapper-2", "quote-1"])
        #expect(merged.first?.title == "fresh boost")
    }

    @Test func appendingSkipsAnAlreadyLoadedSemanticIdentityWithoutReorderingIt() {
        var state = TimelineState<TimelineFixture>()
        let initialRequest = state.beginInitial()
        #expect(initialRequest != nil)
        guard let initialRequest else { return }

        _ = state.replaceFirstPage(
            [
                TimelineFixture(id: "a", title: "original A", cursor: "a"),
                TimelineFixture(id: "b", title: "B", cursor: "b")
            ],
            pageInfo: pageInfo(hasNextPage: true, startCursor: "a", endCursor: "b"),
            identifier: \.id,
            for: initialRequest
        )
        _ = state.finish(initialRequest, outcome: .success)

        let moreRequest = state.beginMore()
        #expect(moreRequest != nil)
        guard let moreRequest else { return }

        let applied = state.appendPage(
            [
                TimelineFixture(id: "a", title: "duplicate A", cursor: "new-a"),
                TimelineFixture(id: "c", title: "C", cursor: "c")
            ],
            pageInfo: pageInfo(hasNextPage: false, startCursor: "new-a", endCursor: "c"),
            identifier: \.id,
            for: moreRequest
        )

        #expect(applied)
        #expect(state.edges.map(\.id) == ["a", "b", "c"])
        #expect(state.edges.first?.title == "original A")
    }

    @Test func inPlaceAppendingKeepsTheFirstOfEveryDuplicate() {
        let existing = [
            TimelineFixture(id: "a", title: "first A", cursor: "a"),
            TimelineFixture(id: "a", title: "duplicate A", cursor: "duplicate-a"),
            TimelineFixture(id: "b", title: "B", cursor: "b")
        ]
        let incoming = [
            TimelineFixture(id: "b", title: "duplicate B", cursor: "duplicate-b"),
            TimelineFixture(id: "c", title: "C", cursor: "c"),
            TimelineFixture(id: "c", title: "duplicate C", cursor: "duplicate-c")
        ]
        var merged = existing

        TimelineMergePolicy.append(incoming, to: &merged, identifier: \.id)

        #expect(merged.map(\.title) == ["first A", "B", "C"])
    }

    @Test func partialNetworkEmissionMergesIntoCachedItemsWithoutDestroyingThem() {
        var state = TimelineState<TimelineFixture>()
        let request = state.beginInitial()
        #expect(request != nil)
        guard let request else { return }

        _ = state.replaceFirstPage(
            [
                TimelineFixture(id: "cached", title: "cached", cursor: "cached"),
                TimelineFixture(id: "preserved", title: "preserved", cursor: "preserved")
            ],
            pageInfo: pageInfo(hasNextPage: true, startCursor: "cached", endCursor: "preserved"),
            identifier: \.id,
            for: request
        )

        let applied = state.applyRefreshSnapshot(
            TimelineRefreshSnapshot(
                edges: [TimelineFixture(id: "cached", title: "network update", cursor: "network-cached")],
                pageInfo: pageInfo(hasNextPage: true, startCursor: "network-cached", endCursor: "network-cached"),
                isPartial: true
            ),
            identifier: \.id,
            for: request
        )
        _ = state.finish(request, outcome: .partialSuccess("field unavailable"))

        #expect(applied)
        #expect(state.edges.map(\.id) == ["cached", "preserved"])
        #expect(state.edges.first?.title == "network update")
        #expect(state.errorMessage == "field unavailable")
    }

    @Test func partialGraphQLErrorWithUsableDataIsNonDestructive() {
        let disposition = TimelineResponsePolicy.disposition(
            hasConnection: true,
            incomingCount: 1,
            hasExistingContent: true,
            hasErrors: true
        )

        #expect(disposition == .usableWithWarning)
    }

    @Test func successfulEmptyConnectionRemainsAnExplicitEmptyState() {
        let disposition = TimelineResponsePolicy.disposition(
            hasConnection: true,
            incomingCount: 0,
            hasExistingContent: false,
            hasErrors: false
        )

        #expect(disposition == .usable)
    }

    @Test func successfulEmptyInitialPageCompletesWithoutAnError() {
        var state = TimelineState<TimelineFixture>()
        let request = state.beginInitial()
        #expect(request != nil)
        guard let request else { return }

        _ = state.replaceFirstPage(
            [],
            pageInfo: pageInfo(hasNextPage: false, startCursor: nil, endCursor: nil),
            identifier: \.id,
            for: request
        )
        _ = state.finish(request, outcome: .success)

        #expect(state.hasLoadedInitial)
        #expect(state.edges.isEmpty)
        #expect(state.errorMessage == nil)
        #expect(!state.isInitialLoading)
    }

    @Test func graphQLErrorWithoutUsableDataIsVisibleFailure() {
        let disposition = TimelineResponsePolicy.disposition(
            hasConnection: false,
            incomingCount: 0,
            hasExistingContent: false,
            hasErrors: true
        )

        #expect(disposition == .failure)
    }

    @Test func partialRefreshSnapshotOnEmptyStateAppliesFirstPageInfoForPagination() {
        var state = TimelineState<TimelineFixture>()
        let request = state.beginInitial()
        #expect(request != nil)
        guard let request else { return }

        let snapshot = TimelineRefreshSnapshot(
            edges: [
                TimelineFixture(id: "a", title: "A", cursor: "a"),
                TimelineFixture(id: "b", title: "B", cursor: "b")
            ],
            pageInfo: pageInfo(hasNextPage: true, startCursor: "a", endCursor: "b"),
            isPartial: true
        )

        let applied = state.applyRefreshSnapshot(snapshot, identifier: \.id, for: request)
        _ = state.finish(request, outcome: .partialSuccess(TimelineRefreshWarning.localizedMessage))

        #expect(applied)
        #expect(state.edges.map(\.id) == ["a", "b"])
        #expect(state.hasNextPage)
        #expect(state.startCursor == "a")
        #expect(state.endCursor == "b")
        #expect(state.canLoadMore)
        #expect(state.failedRequestKind == .initial)
    }

    @Test func failedRequestKindTracksFailuresAndClearsOnSuccessCancellationAndNextStart() throws {
        var state = TimelineState<TimelineFixture>()

        let initialFailRaw = state.beginInitial()
        let initialFail = try #require(initialFailRaw)
        _ = state.finish(initialFail, outcome: .failure("offline"))
        #expect(state.failedRequestKind == .initial)

        let initialRetryRaw = state.beginInitial()
        let initialRetry = try #require(initialRetryRaw)
        #expect(state.failedRequestKind == nil)
        _ = state.replaceFirstPage(
            [TimelineFixture(id: "a", title: "A", cursor: "a")],
            pageInfo: TimelinePageInfo(hasPreviousPage: true, hasNextPage: true, startCursor: "a", endCursor: "a"),
            identifier: \.id,
            for: initialRetry
        )
        _ = state.finish(initialRetry, outcome: .success)
        #expect(state.failedRequestKind == nil)

        let olderFailRaw = state.beginMore()
        let olderFail = try #require(olderFailRaw)
        _ = state.finish(olderFail, outcome: .partialSuccess("older failed"))
        #expect(state.failedRequestKind == .older)

        let newerCancelRaw = state.beginNewer()
        let newerCancel = try #require(newerCancelRaw)
        #expect(state.failedRequestKind == nil)
        _ = state.finish(newerCancel, outcome: .cancelled)
        #expect(state.failedRequestKind == nil)

        let newerFailRaw = state.beginNewer()
        let newerFail = try #require(newerFailRaw)
        _ = state.finish(newerFail, outcome: .partialSuccess("newer failed"))
        #expect(state.failedRequestKind == .newer)

        let refreshRequestRaw = state.beginRefresh()
        let refreshRequest = try #require(refreshRequestRaw)
        state.discardStaleRequestForNewOwner()
        #expect(state.failedRequestKind == nil)
        #expect(!state.isCurrent(refreshRequest))
    }

    @Test func deletionFenceRecordsDeletedIDsAndFiltersDirectAndSharedMatches() {
        var state = TimelineState<TimelineFixture>()
        state.recordDeletedPost(id: "deleted-post")

        #expect(state.deletedPostIDs.contains("deleted-post"))

        let incoming = [
            TimelineFixture(id: "deleted-post", title: "direct", cursor: "c1"),
            TimelineFixture(id: "share-wrapper", title: "shared", cursor: "c2"),
            TimelineFixture(id: "kept-post", title: "kept", cursor: "c3")
        ]
        let filtered = state.filteringDeleted(incoming) { fixture in
            PostListItemIdentity(
                rowID: fixture.id,
                postID: fixture.id,
                displayedPostID: fixture.id == "share-wrapper" ? "deleted-post" : nil
            )
        }

        #expect(filtered.map(\.id) == ["kept-post"])
    }

    private func pageInfo(
        hasNextPage: Bool = false,
        startCursor: String? = "start",
        endCursor: String? = "end"
    ) -> TimelinePageInfo {
        TimelinePageInfo(
            hasPreviousPage: false,
            hasNextPage: hasNextPage,
            startCursor: startCursor,
            endCursor: endCursor
        )
    }
}

private struct TimelineFixture: Equatable {
    let id: String
    let title: String
    let cursor: String
}

struct TimelineStateOlderProgressTests {
    // F13: an older page that returns to an already requested cursor without new rows stalls.
    @Test func olderPageReturningToVisitedCursorStallsInsteadOfCycling() throws {
        var state = TimelineState<TimelineFixture>()
        let initialToken = state.beginInitial()
        let initial = try #require(initialToken)
        _ = state.replaceFirstPage(
            [TimelineFixture(id: "a", title: "A", cursor: "c1")],
            pageInfo: TimelinePageInfo(hasPreviousPage: false, hasNextPage: true, startCursor: "c1", endCursor: "c1"),
            identifier: \.id,
            for: initial
        )
        _ = state.finish(initial, outcome: .success)

        let firstToken = state.beginMore()
        let first = try #require(firstToken)
        _ = state.appendPage(
            [TimelineFixture(id: "a", title: "A", cursor: "c1")],
            pageInfo: TimelinePageInfo(hasPreviousPage: false, hasNextPage: true, startCursor: "c2", endCursor: "c2"),
            identifier: \.id,
            for: first
        )
        _ = state.finish(first, outcome: .success)
        #expect(!state.isOlderPaginationStalled)
        #expect(state.endCursor == "c2")

        let secondToken = state.beginMore()
        let second = try #require(secondToken)
        _ = state.appendPage(
            [TimelineFixture(id: "a", title: "A", cursor: "c1")],
            pageInfo: TimelinePageInfo(hasPreviousPage: false, hasNextPage: true, startCursor: "c1", endCursor: "c1"),
            identifier: \.id,
            for: second
        )
        #expect(state.isOlderPaginationStalled)
        #expect(state.endCursor == "c2")
        #expect(state.hasNextPage)
    }

    @Test func exhaustedOlderPageWithoutRowsEndsPaginationWithoutStalling() throws {
        var state = TimelineState<TimelineFixture>()
        let initialToken = state.beginInitial()
        let initial = try #require(initialToken)
        _ = state.replaceFirstPage(
            [TimelineFixture(id: "a", title: "A", cursor: "c1")],
            pageInfo: TimelinePageInfo(hasPreviousPage: false, hasNextPage: true, startCursor: "c1", endCursor: "c1"),
            identifier: \.id,
            for: initial
        )
        _ = state.finish(initial, outcome: .success)

        let olderToken = state.beginMore()
        let older = try #require(olderToken)
        _ = state.appendPage(
            [],
            pageInfo: TimelinePageInfo(hasPreviousPage: false, hasNextPage: false, startCursor: nil, endCursor: nil),
            identifier: \.id,
            for: older
        )
        #expect(!state.isOlderPaginationStalled)
        #expect(!state.hasNextPage)
    }
}
