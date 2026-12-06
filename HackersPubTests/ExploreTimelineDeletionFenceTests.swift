import Foundation
@testable import HackersPub
import Testing

struct ExploreTimelineDeletionFenceTests {
    private struct Edge: ExploreTimelineEdge {
        let cursor: String
        let timelineListID: String
        let postID: String
        let displayedPostID: String?

        init(
            timelineListID: String,
            postID: String? = nil,
            displayedPostID: String? = nil
        ) {
            cursor = "cursor-\(timelineListID)"
            self.timelineListID = timelineListID
            self.postID = postID ?? timelineListID
            self.displayedPostID = displayedPostID
        }

        var postContentListIdentity: PostListItemIdentity {
            PostListItemIdentity(
                rowID: timelineListID,
                postID: postID,
                displayedPostID: displayedPostID
            )
        }
    }

    @Test("SOC-8/POST-11: deletion before a pending page fences non-cooperative completion")
    @MainActor
    func deletionBeforePendingResponseFencesNonCooperativeCompletion() throws {
        let store = ExploreTimelineScopeStore<Edge>()
        let pendingInitial = try #require(store.startInitialLoadIfNeeded())

        let result = store.applyPostContentEvent(.postDeleted(postID: "post-1"))
        let replay = try #require(result.replay)

        #expect(result == .applied(replay: replay))
        #expect(!store.isCurrent(pendingInitial))
        #expect(store.isCurrent(replay))
        #expect(replay.operation == .initial)
        #expect(store.isLoadingInitial)

        _ = store.resolve(
            pendingInitial,
            with: .success(success(page([Edge(timelineListID: "post-1")])))
        )

        #expect(store.edges.isEmpty)

        _ = store.resolve(
            replay,
            with: .success(
                ExploreTimelineFetchResult(
                    page: page([
                        Edge(timelineListID: "post-1"),
                        Edge(timelineListID: "share-post-1", displayedPostID: "post-1"),
                        Edge(timelineListID: "post-2")
                    ]),
                    errorMessage: "Explore network request failed"
                )
            )
        )

        #expect(store.edges.map(\.timelineListID) == ["post-2"])
        #expect(store.hasLoadedInitial)
        #expect(!store.isLoading)
        #expect(store.errorMessage == "Explore network request failed")
    }

    @Test("FUN-10: post deletion notification fences active scope replay while updating hidden scope")
    @MainActor
    func deletionNotificationFencesActiveScopeAndUpdatesHiddenScope() throws {
        let local = ExploreTimelineScopeStore<Edge>()
        let global = ExploreTimelineScopeStore<Edge>()

        let pendingLocalInitial = try #require(local.startInitialLoadIfNeeded())
        global.replaceInitial(
            with: page([
                Edge(timelineListID: "post-1"),
                Edge(timelineListID: "share-post-1", postID: "share-post-1", displayedPostID: "post-1"),
                Edge(timelineListID: "global-surviving")
            ])
        )

        let handled = ExploreTimelinePostContentSync.handleNotification(
            Notification(name: .postContentDidChange, object: PostContentEvent.postDeleted(postID: "post-1")),
            localStore: local,
            globalStore: global
        )

        #expect(handled)
        #expect(local.deletionFenceRevision == 1)
        #expect(global.deletionFenceRevision == 1)
        #expect(!local.isCurrent(pendingLocalInitial))
        let replay = try #require(local.consumePendingPostContentReplay())
        #expect(local.isCurrent(replay))
        #expect(global.consumePendingPostContentReplay() == nil)
        #expect(global.edges.map(\.timelineListID) == ["global-surviving"])
        #expect(global.deletedPostIDs.contains("post-1"))
        #expect(local.deletedPostIDs.contains("post-1"))

        _ = local.resolve(
            pendingLocalInitial,
            with: .success(success(page([Edge(timelineListID: "post-1")])))
        )
        #expect(local.edges.isEmpty)

        _ = local.resolve(
            replay,
            with: .success(
                success(
                    page([
                        Edge(timelineListID: "post-1"),
                        Edge(timelineListID: "share-post-1", displayedPostID: "post-1"),
                        Edge(timelineListID: "local-surviving")
                    ])
                )
            )
        )
        #expect(local.edges.map(\.timelineListID) == ["local-surviving"])
    }

    @Test("FUN-10: non-post-content notifications are ignored by ExploreTimelinePostContentSync")
    @MainActor
    func nonPostContentNotificationIsIgnored() {
        let local = ExploreTimelineScopeStore<Edge>()
        let global = ExploreTimelineScopeStore<Edge>()

        let handled = ExploreTimelinePostContentSync.handleNotification(
            Notification(name: .postContentDidChange, object: "unexpected-payload"),
            localStore: local,
            globalStore: global
        )

        #expect(!handled)
        #expect(local.deletionFenceRevision == 0)
        #expect(global.deletionFenceRevision == 0)
        #expect(local.deletedPostIDs.isEmpty)
        #expect(global.deletedPostIDs.isEmpty)
    }

    private func page(_ edges: [Edge]) -> ExploreTimelinePage<Edge> {
        ExploreTimelinePage(
            edges: edges,
            pageInfo: ExploreTimelinePageInfo(
                hasPreviousPage: false,
                hasNextPage: false,
                startCursor: edges.first?.cursor,
                endCursor: edges.last?.cursor
            )
        )
    }

    private func success(_ page: ExploreTimelinePage<Edge>) -> ExploreTimelineFetchResult<Edge> {
        ExploreTimelineFetchResult(page: page, errorMessage: nil)
    }
}
