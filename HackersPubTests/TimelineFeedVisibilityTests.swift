import Apollo
import Foundation
@testable import HackersPub
import Observation
import Testing

/// Feeds against JSON answers and stores of their own.
@MainActor
@Suite("Feed rows and shared post state")
struct TimelineFeedVisibilityTests {
    private static let bookmarksQuery = HackersPub.BookmarksQuery.operationName
    private static let localQuery = HackersPub.LocalTimelineQuery.operationName

    private let visibility = makeVisibility()

    private func bookmarks(_ posts: [String], end: String? = nil) -> StubNetworkTransport.Answer {
        .data(#"{"bookmarks": \#(PostJSON.connection(posts, end: end))}"#)
    }

    private func bookmarkFeed(
        _ answers: [StubNetworkTransport.Answer]
    ) -> (TimelineFeedController<BookmarkEdge>, StubNetworkTransport) {
        let transport = StubNetworkTransport([Self.bookmarksQuery: answers])
        let controller = TimelineFeedController(
            source: .bookmarks(.all, client: transport.makeClient()),
            visibility: visibility
        )
        return (controller, transport)
    }

    private func ids(_ controller: TimelineFeedController<BookmarkEdge>) -> [String] {
        controller.visibleState.edges.map(\.node.id)
    }

    /// Runs the feed as its view does while it is on screen.
    private func supervising(
        _ controller: TimelineFeedController<some Any>,
        _ body: () async throws -> Void
    ) async rethrows {
        let supervisor = Task { await controller.supervise() }
        await expectEventually { controller.timelineState.hasLoadedInitial && !controller.timelineState.isLoading }
        do {
            try await body()
        } catch {
            controller.cancelAll()
            await supervisor.value
            throw error
        }
        controller.cancelAll()
        await supervisor.value
    }

    private func bookmarkChange(_ id: String, _ isBookmarked: Bool) -> Notification {
        Notification(
            name: .postContentDidChange,
            object: PostContentEvent.bookmarkChanged(postID: id, isBookmarked: isBookmarked)
        )
    }

    @Test("The first load may use the cache; refreshing and paging may not")
    func fetchBehaviors() async throws {
        let (controller, transport) = bookmarkFeed([
            bookmarks([PostJSON.note("a")], end: "a-end"), bookmarks([PostJSON.note("b")]), bookmarks([PostJSON.note("a")])
        ])
        await supervising(controller) {
            controller.loadMore()
            await expectEventually { ids(controller) == ["a", "b"] }
            await controller.refresh()
        }
        #expect(transport.requests.map(\.after).prefix(3) == [nil, "a-end", nil])
        #expect(transport.requests.first?.behavior == .CacheAndNetwork)
        #expect(transport.requests.dropFirst().allSatisfy { $0.behavior == .NetworkOnly })
    }

    @Test("A pull to refresh whose task SwiftUI cancels still loads the new rows")
    func cancelledPullStillRefreshes() async {
        let (controller, transport) = bookmarkFeed([
            bookmarks([PostJSON.note("a")]), bookmarks([PostJSON.note("b"), PostJSON.note("a")])
        ])
        await supervising(controller) {
            let pull = Task { await controller.refresh() }
            pull.cancel()
            await pull.value
            #expect(ids(controller) == ["b", "a"])
        }
        #expect(transport.requests.count == 2)
    }

    @Test("Removing a bookmark hides the row; a rolled back change brings it back")
    func unbookmarkedRowsAreHidden() async throws {
        let (controller, _) = bookmarkFeed([bookmarks([PostJSON.note("a"), PostJSON.note("b")])])
        try await supervising(controller) {
            let ticket = try #require(visibility.interactions.begin(.bookmark(false), on: "a"))
            #expect(ids(controller) == ["b"])
            visibility.interactions.rollback(ticket)
            #expect(ids(controller) == ["a", "b"])
        }
    }

    @Test("A refresh updates the counts of rows that are already known, also of a boosted original")
    func refreshUpdatesCounts() async throws {
        func answer(shares: Int) -> StubNetworkTransport.Answer {
            let boost = PostJSON.boost("boost", by: "bob", of: (id: "original", author: "carol"))
            return bookmarks([PostJSON.note("a"), boost].map {
                $0.replacing(/"shares": \d+/, with: "\"shares\": \(shares)")
            })
        }
        let (controller, _) = bookmarkFeed([answer(shares: 3), answer(shares: 8)])
        try await supervising(controller) {
            let note = try #require(visibility.interactions.entry(forID: "a"))
            let original = try #require(visibility.interactions.entry(forID: "original"))
            #expect(note.shares == 3)
            #expect(original.shares == 3)
            await controller.refresh()
            #expect(note.shares == 8)
            #expect(original.shares == 8)
        }
    }

    @Test("BUG-15b: a bookmark added elsewhere refreshes without cutting the loaded list")
    func newBookmarkMerges() async throws {
        let (controller, transport) = bookmarkFeed([
            bookmarks([PostJSON.note("b")], end: "b-end"),
            bookmarks([PostJSON.note("c")], end: "c-end"),
            bookmarks([PostJSON.note("a"), PostJSON.note("b")], end: "refresh-end")
        ])
        await supervising(controller) {
            controller.loadMore()
            await expectEventually { ids(controller) == ["b", "c"] }
            controller.handlePostContentNotification(bookmarkChange("a", true))
            await expectEventually { ids(controller) == ["a", "b", "c"] }
            #expect(controller.timelineState.endCursor == "c-end")
        }
        #expect(transport.requests.map(\.after) == [nil, "b-end", nil])
    }

    @Test("A bookmark added while the feed is off screen shows when it returns")
    func newBookmarkWhileHidden() async throws {
        let (controller, _) = bookmarkFeed([bookmarks([PostJSON.note("b")]), bookmarks([PostJSON.note("a"), PostJSON.note("b")])])
        await supervising(controller) {}
        controller.handlePostContentNotification(bookmarkChange("a", true))
        #expect(ids(controller) == ["b"])
        await supervising(controller) {
            await expectEventually { ids(controller) == ["a", "b"] }
        }
    }

    @Test("Deleting or blocking hides rows by author, original author and booster, and wakes the view")
    func deletionsAndBlocks() async throws {
        let edges = [
            (PostJSON.note("own", by: "ada"), "null"),
            (PostJSON.boost("boost", by: "bob", of: (id: "original", author: "carol")), "null"),
            (PostJSON.note("shared", by: "dave"), PostJSON.actor("erin")),
            (PostJSON.note("kept", by: "frank"), "null")
        ].map { node, sharer in
            """
            {"__typename": "Edge", "cursor": "c", "added": "2026-01-01T00:00:00Z", "sharersCount": 0,
             "lastSharer": \(sharer), "node": \(node)}
            """
        }
        let json = """
        {"publicTimeline": {"__typename": "Connection", "edges": [\(edges.joined(separator: ","))],
          "pageInfo": {"__typename": "PageInfo", "hasPreviousPage": false, "hasNextPage": false,
                       "startCursor": null, "endCursor": null}}}
        """
        let transport = StubNetworkTransport([Self.localQuery: [.data(json)]])
        let controller = TimelineFeedController(
            source: .localTimeline(client: transport.makeClient()),
            visibility: visibility
        )
        func rows() -> [String] { controller.visibleState.edges.map(\.node.id) }

        await supervising(controller) {
            #expect(rows() == ["own", "boost", "shared", "kept"])
            for (step, expected) in [
                ({ visibility.delete("own") }, ["boost", "shared", "kept"]),
                ({ visibility.block("bob") }, ["shared", "kept"]),
                ({ visibility.block("erin") }, ["kept"])
            ] as [(() -> Void, [String])] {
                let probe = ChangeProbe()
                withObservationTracking { _ = rows() } onChange: {
                    MainActor.assumeIsolated { probe.changed = true }
                }
                step()
                #expect(probe.changed)
                #expect(rows() == expected)
            }
        }
    }
}

@MainActor
private final class ChangeProbe {
    var changed = false
}
