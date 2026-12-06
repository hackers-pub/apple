@testable import HackersPub
import Testing

struct BookmarkFeedIdentityTests {
    private struct BookmarkItem: Equatable {
        let postID: String
        let cursor: String
    }

    @Test("SOC-20: cursor changes cannot create a second row for the same post")
    func removesExistingAndRepeatedPostIDs() {
        let existingPost = BookmarkItem(postID: "post-1", cursor: "new-cursor-1")
        let firstNewPost = BookmarkItem(postID: "post-2", cursor: "cursor-2")
        let repeatedNewPost = BookmarkItem(postID: "post-2", cursor: "new-cursor-2")
        let incoming = [existingPost, firstNewPost, repeatedNewPost]

        let result = BookmarkFeedIdentity.itemsExcludingKnownIDs(
            incoming,
            knownIDs: ["post-1"],
            id: \.postID
        )

        #expect(result == [firstNewPost])
    }

    @Test("SOC-20: newly accepted bookmark rows retain server order")
    func preservesIncomingOrderForUniquePostIDs() {
        let firstPost = BookmarkItem(postID: "post-3", cursor: "cursor-3")
        let secondPost = BookmarkItem(postID: "post-2", cursor: "cursor-2")
        let incoming = [firstPost, secondPost]

        let result = BookmarkFeedIdentity.itemsExcludingKnownIDs(
            incoming,
            knownIDs: [],
            id: \.postID
        )

        #expect(result == incoming)
    }

    @Test("SOC-20: duplicate first-page cursors cannot change the unique pagination trigger")
    func normalizesInitialPageBeforeComputingPaginationTrigger() {
        let firstPost = BookmarkItem(postID: "post-1", cursor: "cursor-1")
        let lastUniquePost = BookmarkItem(postID: "post-2", cursor: "cursor-2")
        let duplicateLastEdge = BookmarkItem(postID: "post-1", cursor: "cursor-3")

        let normalized = BookmarkFeedIdentity.normalizedPage(
            [firstPost, lastUniquePost, duplicateLastEdge],
            id: \.postID
        )

        #expect(normalized.items == [firstPost, lastUniquePost])
        #expect(normalized.paginationTriggerID == "post-2")
    }

    @Test("L12: loadMore preserves hasPreviousPage, pendingNewerCursor, and original startCursor")
    func loadMorePreservesNewerPaginationStateAndStartCursor() {
        let initialEdges = [
            BookmarkItem(postID: "post-1", cursor: "cursor-1"),
            BookmarkItem(postID: "post-2", cursor: "cursor-2")
        ]
        var state = BookmarkFeedResponseState(
            edges: initialEdges,
            hasLoadedInitial: true,
            errorMessage: "Stale error",
            failedRequestKind: .older,
            hasPreviousPage: true,
            hasNextPage: true,
            startCursor: "cursor-1",
            endCursor: "cursor-2",
            pendingNewerCursor: "cursor-newer"
        )
        let olderPage = [
            BookmarkItem(postID: "post-2", cursor: "duplicate-cursor-2"),
            BookmarkItem(postID: "post-3", cursor: "cursor-3")
        ]

        BookmarkFeedResponsePolicy.applyListResponse(
            connection: BookmarkFeedConnectionSnapshot(
                edges: olderPage,
                pageInfo: BookmarkFeedPageInfo(
                    hasPreviousPage: false,
                    hasNextPage: false,
                    startCursor: "cursor-page-2-start",
                    endCursor: "cursor-3"
                )
            ),
            graphQLErrorMessages: [],
            reset: false,
            requestKind: .older,
            to: &state,
            id: \.postID
        )

        #expect(state.edges == initialEdges + [BookmarkItem(postID: "post-3", cursor: "cursor-3")])
        #expect(state.hasPreviousPage)
        #expect(state.pendingNewerCursor == "cursor-newer")
        #expect(state.startCursor == "cursor-1")
        #expect(!state.hasNextPage)
        #expect(state.endCursor == "cursor-3")
        #expect(state.errorMessage == nil)
        #expect(state.failedRequestKind == nil)
    }

    @Test("L12: loadMore initializes startCursor only when it was previously nil")
    func loadMoreBackfillsNilStartCursorWithoutClearingNewerState() {
        var state = BookmarkFeedResponseState<BookmarkItem>(
            edges: [],
            hasLoadedInitial: true,
            hasPreviousPage: true,
            hasNextPage: true,
            startCursor: nil,
            endCursor: "cursor-0",
            pendingNewerCursor: "cursor-newer"
        )
        let incoming = [BookmarkItem(postID: "post-1", cursor: "cursor-1")]

        BookmarkFeedResponsePolicy.applyListResponse(
            connection: BookmarkFeedConnectionSnapshot(
                edges: incoming,
                pageInfo: BookmarkFeedPageInfo(
                    hasPreviousPage: false,
                    hasNextPage: true,
                    startCursor: "cursor-1",
                    endCursor: "cursor-1"
                )
            ),
            graphQLErrorMessages: [],
            reset: false,
            requestKind: .older,
            to: &state,
            id: \.postID
        )

        #expect(state.edges == incoming)
        #expect(state.startCursor == "cursor-1")
        #expect(state.endCursor == "cursor-1")
        #expect(state.hasNextPage)
        #expect(state.hasPreviousPage)
        #expect(state.pendingNewerCursor == "cursor-newer")
    }

    @Test("FUN-13/L12: loadMore GraphQL error preserves pagination cursors and newer state for retry")
    func loadMoreGraphQLErrorPreservesStateAndRecordsOlderRetryKind() {
        let existing = [BookmarkItem(postID: "post-1", cursor: "cursor-1")]
        var state = BookmarkFeedResponseState(
            edges: existing,
            hasLoadedInitial: true,
            hasPreviousPage: true,
            hasNextPage: true,
            startCursor: "cursor-1",
            endCursor: "cursor-1",
            pendingNewerCursor: "cursor-newer"
        )

        BookmarkFeedResponsePolicy.applyListResponse(
            connection: nil,
            graphQLErrorMessages: ["Pagination failed"],
            reset: false,
            requestKind: .older,
            to: &state,
            id: \.postID,
            fallbackErrorMessage: "Unknown error"
        )

        #expect(state.edges == existing)
        #expect(state.hasPreviousPage)
        #expect(state.pendingNewerCursor == "cursor-newer")
        #expect(state.hasNextPage)
        #expect(state.startCursor == "cursor-1")
        #expect(state.endCursor == "cursor-1")
        #expect(state.errorMessage == "Pagination failed")
        #expect(state.failedRequestKind == .older)

        let olderEdge = BookmarkItem(postID: "post-2", cursor: "cursor-2")
        BookmarkFeedResponsePolicy.applyListResponse(
            connection: BookmarkFeedConnectionSnapshot(
                edges: [olderEdge],
                pageInfo: BookmarkFeedPageInfo(
                    hasPreviousPage: false,
                    hasNextPage: true,
                    startCursor: "cursor-2",
                    endCursor: "cursor-2"
                )
            ),
            graphQLErrorMessages: ["Partial older warning"],
            reset: false,
            requestKind: .older,
            to: &state,
            id: \.postID,
            fallbackErrorMessage: "Unknown error"
        )

        #expect(state.edges == existing + [olderEdge])
        #expect(state.hasPreviousPage)
        #expect(state.pendingNewerCursor == "cursor-newer")
        #expect(state.startCursor == "cursor-1")
        #expect(state.endCursor == "cursor-2")
        #expect(state.hasNextPage)
        #expect(state.errorMessage == "Partial older warning")
        #expect(state.failedRequestKind == .older)
    }
}
