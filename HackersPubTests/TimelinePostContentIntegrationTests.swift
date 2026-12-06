@testable import HackersPub
import Testing

struct TimelinePostContentIntegrationTests {
    @Test func sharedTimelinePostsExposeTypedNestedQuotes() {
        assertPostAndNestedQuoteConformance(
            HackersPub.PublicTimelineQuery.Data.PublicTimeline.Edge.Node.SharedPost.self
        )
        assertPostAndNestedQuoteConformance(
            HackersPub.PersonalTimelineQuery.Data.PersonalTimeline.Edge.Node.SharedPost.self
        )
        assertPostAndNestedQuoteConformance(
            HackersPub.LocalTimelineQuery.Data.PublicTimeline.Edge.Node.SharedPost.self
        )
    }

    @Test func deletingAnOriginalPostRemovesItsSharedRowsAcrossAllTimelineStatesWithoutResettingOlderPagination() {
        assertDeletedRowsPreserveOlderPagination(rows: deletedRows(for: PublicTimelineFeed.self))
        assertDeletedRowsPreserveOlderPagination(rows: deletedRows(for: PersonalTimelineFeed.self))
        assertDeletedRowsPreserveOlderPagination(rows: deletedRows(for: LocalTimelineFeed.self))
    }

    @Test func deletingAnUnloadedPostRecordsFenceWithoutDisruptingExistingPagination() {
        var state = TimelineState<TimelinePostContentFixture<PublicTimelineFeed>>()
        let initialRequest = state.beginInitial()
        #expect(initialRequest != nil)
        guard let initialRequest else { return }

        _ = state.replaceFirstPage(
            [TimelinePostContentFixture(rowID: "kept", postID: "kept", displayedPostID: nil)],
            pageInfo: TimelinePageInfo(
                hasPreviousPage: false,
                hasNextPage: true,
                startCursor: "kept-cursor",
                endCursor: "kept-cursor"
            ),
            identifier: \.rowID,
            for: initialRequest
        )
        _ = state.finish(initialRequest, outcome: .success)

        let identity: (TimelinePostContentFixture<PublicTimelineFeed>) -> PostListItemIdentity = {
            PostListItemIdentity(
                rowID: $0.rowID,
                postID: $0.postID,
                displayedPostID: $0.displayedPostID
            )
        }
        applyTimelinePostContentEvent(.postDeleted(postID: "not-yet-loaded"), to: &state, identity: identity)

        #expect(state.deletedPostIDs.contains("not-yet-loaded"))
        #expect(state.edges.map(\.rowID) == ["kept"])
        #expect(state.hasNextPage)
        #expect(state.endCursor == "kept-cursor")

        let incoming = [
            TimelinePostContentFixture<PublicTimelineFeed>(
                rowID: "not-yet-loaded",
                postID: "not-yet-loaded",
                displayedPostID: nil
            ),
            TimelinePostContentFixture<PublicTimelineFeed>(
                rowID: "share-of-deleted",
                postID: "share-of-deleted",
                displayedPostID: "not-yet-loaded"
            ),
            TimelinePostContentFixture<PublicTimelineFeed>(
                rowID: "next",
                postID: "next",
                displayedPostID: nil
            )
        ]
        #expect(state.filteringDeleted(incoming, identity: identity).map(\.rowID) == ["next"])
    }

    private func deletedRows<Feed>(for _: Feed.Type) -> [TimelinePostContentFixture<Feed>] {
        [
            TimelinePostContentFixture(
                rowID: "share-original",
                postID: "share",
                displayedPostID: "original"
            ),
            TimelinePostContentFixture(
                rowID: "original",
                postID: "original",
                displayedPostID: nil
            ),
            TimelinePostContentFixture(
                rowID: "retained",
                postID: "retained",
                displayedPostID: nil
            )
        ]
    }

    private func assertDeletedRowsPreserveOlderPagination<Feed>(
        rows: [TimelinePostContentFixture<Feed>]
    ) {
        var state = TimelineState<TimelinePostContentFixture<Feed>>()
        let initialRequest = state.beginInitial()
        #expect(initialRequest != nil)
        guard let initialRequest else { return }

        _ = state.replaceFirstPage(
            rows,
            pageInfo: TimelinePageInfo(
                hasPreviousPage: false,
                hasNextPage: true,
                startCursor: "share-cursor",
                endCursor: "retained-cursor"
            ),
            identifier: \.rowID,
            for: initialRequest
        )
        _ = state.finish(initialRequest, outcome: .success)

        applyTimelinePostContentEvent(.postDeleted(postID: "original"), to: &state) {
            PostListItemIdentity(
                rowID: $0.rowID,
                postID: $0.postID,
                displayedPostID: $0.displayedPostID
            )
        }

        #expect(state.edges.map(\.rowID) == ["retained"])
        #expect(state.hasNextPage)
        #expect(state.endCursor == "retained-cursor")
        #expect(state.beginMore() != nil)
    }

    private func assertPostAndNestedQuoteConformance<Post: PostProtocol>(_: Post.Type) {
        assertQuotedPostConformance(Post.QuotedPostType.self)
    }

    private func assertQuotedPostConformance(_: (some QuotedPostProtocol).Type) {}
}

private struct TimelinePostContentFixture<Feed>: Equatable {
    let rowID: String
    let postID: String
    let displayedPostID: String?
}

private enum PublicTimelineFeed {}
private enum PersonalTimelineFeed {}
private enum LocalTimelineFeed {}
