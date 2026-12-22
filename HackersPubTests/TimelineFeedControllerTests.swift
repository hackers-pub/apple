import Apollo
import Foundation
@testable import HackersPub
import Testing

@MainActor
struct TimelineFeedControllerTests {
    @Test func streamedInitialResponsesApplyInArrivalOrder() async {
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [
                response([edge("cached")], hasNextPage: true, startCursor: "cached", endCursor: "cached"),
                response([edge("network")], hasNextPage: false, startCursor: "network", endCursor: "network")
            ]
        )
        let controller = TimelineFeedController(source: fixture.source)
        let supervisor = Task { @MainActor in
            await controller.supervise()
        }

        await waitUntil {
            fixture.initialLoadCount == 1 && controller.timelineState.edges.map(\.id) == ["network"]
        }

        #expect(!controller.timelineState.hasNextPage)
        controller.cancelAll()
        await supervisor.value
    }

    @Test func paginationUsesDirectionalCursorsAndMergesAtTheCorrectEnds() async {
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [
                response(
                    [edge("a")],
                    hasPreviousPage: true,
                    hasNextPage: true,
                    startCursor: "a",
                    endCursor: "a"
                )
            ],
            olderResponse: response([edge("b")], hasNextPage: false, startCursor: "b", endCursor: "b"),
            newerResponse: response([edge("new")], hasNextPage: false, startCursor: "new", endCursor: "new")
        )
        let controller = TimelineFeedController(source: fixture.source)
        let supervisor = Task { @MainActor in
            await controller.supervise()
        }

        await waitUntil { controller.timelineState.edges.map(\.id) == ["a"] }
        #expect(controller.timelineState.canLoadNewer)
        controller.loadMore()
        await waitUntil { controller.timelineState.edges.map(\.id) == ["a", "b"] }
        controller.loadNewer()
        await waitUntil { controller.timelineState.edges.map(\.id) == ["new", "a", "b"] }

        #expect(fixture.olderCursors == ["a"])
        #expect(fixture.newerCursors == ["a"])
        controller.cancelAll()
        await supervisor.value
    }

    @Test func refreshNotificationReplaysThroughTheSharedSupervisor() async {
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [
                response(
                    [edge("cached")],
                    hasNextPage: false,
                    startCursor: "cached",
                    endCursor: "cached"
                )
            ],
            refreshResponse: response([edge("fresh")], hasNextPage: false, startCursor: "fresh", endCursor: "fresh")
        )
        let controller = TimelineFeedController(source: fixture.source)
        let supervisor = Task { @MainActor in
            await controller.supervise()
        }

        await waitUntil { controller.timelineState.edges.map(\.id) == ["cached"] }
        controller.requestRefresh()
        await waitUntil {
            fixture.refreshCounts == [20] && controller.timelineState.edges.map(\.id) == ["fresh"]
        }

        controller.cancelAll()
        await supervisor.value
    }

    @Test func disabledAutomaticInitialLoadStillAllowsExplicitRefresh() async {
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [
                response(
                    [edge("explicit")],
                    hasNextPage: false,
                    startCursor: "explicit",
                    endCursor: "explicit"
                )
            ]
        )
        let controller = TimelineFeedController(source: fixture.source)
        let supervisor = Task { @MainActor in
            await controller.supervise(initialLoadEnabled: false)
        }

        await waitUntil { controller.hasActiveSupervisor }
        #expect(fixture.initialLoadCount == 0)
        #expect(controller.timelineState.edges.isEmpty)

        await controller.refresh()

        #expect(fixture.initialLoadCount == 1)
        #expect(controller.timelineState.edges.map(\.id) == ["explicit"])
        controller.cancelAll()
        await supervisor.value
    }

    private func edge(_ id: String) -> TimelineFeedControllerFixture.Edge {
        makeTimelineEdge(id)
    }

    private func response(
        _ edges: [TimelineFeedControllerFixture.Edge],
        hasPreviousPage: Bool = false,
        hasNextPage: Bool,
        startCursor: String?,
        endCursor: String?
    ) -> TimelineFeedResponse<TimelineFeedControllerFixture.Edge> {
        makeTimelineResponse(
            edges,
            hasPreviousPage: hasPreviousPage,
            hasNextPage: hasNextPage,
            startCursor: startCursor,
            endCursor: endCursor
        )
    }

    private func waitUntil(
        _ condition: @MainActor () -> Bool,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async {
        await waitUntilTimeline(condition, sourceLocation: sourceLocation)
    }
}

@MainActor
struct TimelineFeedControllerRegressionTests {
    @Test func partialInitialResponseOnEmptyStateEnablesPaginationAndLoadsOlderPage() async {
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [
                makeTimelineResponse(
                    [makeTimelineEdge("a")],
                    hasNextPage: true,
                    startCursor: "a",
                    endCursor: "a",
                    errorMessages: ["field unavailable"]
                )
            ],
            olderResponse: makeTimelineResponse(
                [makeTimelineEdge("b")],
                hasNextPage: false,
                startCursor: "b",
                endCursor: "b"
            )
        )
        let controller = TimelineFeedController(source: fixture.source)
        let supervisor = Task { @MainActor in await controller.supervise() }

        await waitUntilTimeline { controller.timelineState.hasLoadedInitial && !controller.timelineState.isLoading }

        #expect(controller.timelineState.edges.map(\.id) == ["a"])
        #expect(controller.timelineState.hasNextPage)
        #expect(controller.timelineState.endCursor == "a")
        #expect(controller.timelineState.canLoadMore)
        #expect(controller.timelineState.errorMessage == TimelineRefreshWarning.localizedMessage)
        #expect(controller.timelineState.failedRequestKind == .initial)

        controller.loadMore()
        await waitUntilTimeline { controller.timelineState.edges.map(\.id) == ["a", "b"] }

        #expect(fixture.olderCursors == ["a"])
        #expect(controller.timelineState.errorMessage == nil)
        #expect(controller.timelineState.failedRequestKind == nil)
        controller.cancelAll()
        await supervisor.value
    }

    @Test func deletionDuringInFlightRefreshPreventsResurrectionOfPostAndReposts() async {
        let refreshGate = AsyncGate()
        let refreshPayload = makeTimelineResponse(
            [
                makeTimelineEdge("fresh"),
                makeTimelineEdge("target"),
                makeTimelineEdge("share-of-target", displayedPostID: "target")
            ],
            hasNextPage: true,
            startCursor: "fresh",
            endCursor: "share-of-target"
        )
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [
                makeTimelineResponse(
                    [makeTimelineEdge("kept"), makeTimelineEdge("target")],
                    hasNextPage: true,
                    startCursor: "kept",
                    endCursor: "target"
                )
            ],
            onFetchRefreshPage: { _ in
                await refreshGate.wait()
                return refreshPayload
            }
        )
        let controller = TimelineFeedController(source: fixture.source)
        let supervisor = Task { @MainActor in await controller.supervise() }
        await waitUntilTimeline { controller.timelineState.edges.map(\.id) == ["kept", "target"] }

        let refreshTask = Task { @MainActor in await controller.refresh() }
        await waitUntilTimeline { refreshGate.isWaiting }
        controller.handlePostContentNotification(postDeletedNotification("target"))
        #expect(controller.timelineState.edges.map(\.id) == ["kept"])

        refreshGate.release()
        await refreshTask.value

        #expect(controller.timelineState.edges.map(\.id) == ["fresh"])
        #expect(controller.timelineState.hasNextPage)
        controller.cancelAll()
        await supervisor.value
    }

    @Test func deletionDuringInFlightLoadMoreAndLoadNewerPreventsResurrectionOfPostAndReposts() async {
        let olderGate = AsyncGate()
        let newerGate = AsyncGate()
        let olderPayload = makeTimelineResponse(
            [
                makeTimelineEdge("older-deleted"),
                makeTimelineEdge("share-of-older", displayedPostID: "older-deleted"),
                makeTimelineEdge("older-kept")
            ],
            hasNextPage: false,
            startCursor: "older-deleted",
            endCursor: "older-kept"
        )
        let newerPayload = makeTimelineResponse(
            [
                makeTimelineEdge("newer-deleted"),
                makeTimelineEdge("share-of-newer", displayedPostID: "newer-deleted"),
                makeTimelineEdge("newer-kept")
            ],
            hasNextPage: false,
            startCursor: "newer-deleted",
            endCursor: "newer-kept"
        )
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [
                makeTimelineResponse(
                    [makeTimelineEdge("kept")],
                    hasPreviousPage: true,
                    hasNextPage: true,
                    startCursor: "kept",
                    endCursor: "kept"
                )
            ],
            onFetchOlder: { _ in await olderGate.wait(); return olderPayload },
            onFetchNewer: { _ in await newerGate.wait(); return newerPayload }
        )
        let controller = TimelineFeedController(source: fixture.source)
        let supervisor = Task { @MainActor in await controller.supervise() }
        await waitUntilTimeline { controller.timelineState.edges.map(\.id) == ["kept"] }

        controller.loadMore()
        await waitUntilTimeline { olderGate.isWaiting }
        controller.handlePostContentNotification(postDeletedNotification("older-deleted"))
        olderGate.release()
        await waitUntilTimeline { !controller.timelineState.isLoadingMore }
        #expect(controller.timelineState.edges.map(\.id) == ["kept", "older-kept"])

        controller.loadNewer()
        await waitUntilTimeline { newerGate.isWaiting }
        controller.handlePostContentNotification(postDeletedNotification("newer-deleted"))
        newerGate.release()
        await waitUntilTimeline { !controller.timelineState.isLoadingNewer }
        #expect(controller.timelineState.edges.map(\.id) == ["newer-kept", "kept", "older-kept"])

        controller.cancelAll()
        await supervisor.value
    }

    @Test func deletionBeforeInitialResponsePreventsResurrectionFromCachedOrNetworkEmission() async {
        let initialGate = AsyncGate()
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [
                makeTimelineResponse(
                    [
                        makeTimelineEdge("deleted-post"),
                        makeTimelineEdge("share-of-deleted", displayedPostID: "deleted-post"),
                        makeTimelineEdge("kept-post")
                    ],
                    hasNextPage: false,
                    startCursor: "deleted-post",
                    endCursor: "kept-post"
                )
            ],
            onFetchInitial: { receive, responses in
                await initialGate.wait()
                responses.forEach(receive)
            }
        )
        let controller = TimelineFeedController(source: fixture.source)
        let supervisor = Task { @MainActor in await controller.supervise() }

        await waitUntilTimeline { initialGate.isWaiting }
        controller.handlePostContentNotification(postDeletedNotification("deleted-post"))
        initialGate.release()
        await waitUntilTimeline { controller.timelineState.hasLoadedInitial && !controller.timelineState.isLoading }

        #expect(controller.timelineState.edges.map(\.id) == ["kept-post"])
        controller.cancelAll()
        await supervisor.value
    }

    @Test("PERF-6, BUG-15: one request refreshes a long feed, and rows below its range stay", arguments: [
        (loaded: 5, requested: 20), (loaded: 200, requested: 200), (loaded: 300, requested: 250)
    ])
    func longFeedRefresh(loaded: Int, requested: Int) async {
        let initialEdges = (0 ..< loaded).map { makeTimelineEdge("post-\($0)") }
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [
                makeTimelineResponse(initialEdges, hasNextPage: true, startCursor: "post-0", endCursor: "end")
            ],
            onFetchRefreshPage: { count in
                let edges = [makeTimelineEdge("new")] + initialEdges.prefix(count - 1)
                return makeTimelineResponse(edges, hasNextPage: true, startCursor: "new", endCursor: "page-end")
            }
        )
        let controller = TimelineFeedController(source: fixture.source, pageSize: 20)
        let supervisor = Task { @MainActor in await controller.supervise() }
        await waitUntilTimeline {
            controller.timelineState.edges.count == loaded && !controller.timelineState.isLoading
        }

        await controller.refresh()

        #expect(fixture.refreshCounts == [requested])
        #expect(controller.timelineState.edges.map(\.id) == ["new"] + initialEdges.map(\.id))
        #expect(controller.timelineState.errorMessage == nil)
        #expect(controller.timelineState.canLoadMore)
        controller.cancelAll()
        await supervisor.value
    }

    @Test("PERF-7: the cached page is on screen while the network request runs")
    func cachedPageShowsAtOnce() async {
        let gate = AsyncGate()
        let network = makeTimelineResponse(
            [makeTimelineEdge("network")], hasNextPage: false, startCursor: nil, endCursor: nil
        )
        var cached = makeTimelineResponse(
            [makeTimelineEdge("cached")], hasNextPage: true, startCursor: nil, endCursor: nil
        )
        cached.isCached = true
        let fixture = TimelineFeedControllerFixture(initialResponses: [cached], onFetchInitial: { receive, responses in
            responses.forEach(receive)
            await gate.wait()
            receive(network)
        })
        let controller = TimelineFeedController(source: fixture.source)
        let supervisor = Task { @MainActor in await controller.supervise() }
        await waitUntilTimeline { gate.isWaiting }
        #expect(controller.visibleState.edges.map(\.id) == ["cached"])
        #expect(TimelineFeedPresentationState(timelineState: controller.visibleState).phase == .content)
        gate.release()
        await waitUntilTimeline { controller.visibleState.edges.map(\.id) == ["network"] }
        controller.cancelAll()
        await supervisor.value
    }

    @Test("A failed request never shows the system's or the server's own text")
    func errorsAreMapped() async {
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [
                makeTimelineResponse(
                    [makeTimelineEdge("a")], hasPreviousPage: true, hasNextPage: true, startCursor: "a", endCursor: "a"
                )
            ],
            onFetchRefreshPage: { _ in throw URLError(.notConnectedToInternet) },
            onFetchOlder: { _ in throw ServiceResponseError.graphQL([GraphQLError(["message": "secret detail"])]) },
            onFetchNewer: { _ in throw URLError(.timedOut) }
        )
        let controller = TimelineFeedController(source: fixture.source)
        let supervisor = Task { @MainActor in await controller.supervise() }
        await waitUntilTimeline { controller.timelineState.hasLoadedInitial && !controller.timelineState.isLoading }
        func text(_ category: UserFacingError.Category) -> String {
            UserFacingError(category: category, context: .timeline).localizedDescription
        }

        await controller.refresh()
        #expect(controller.timelineState.errorMessage == text(.offline))
        controller.loadMore()
        await waitUntilTimeline { controller.timelineState.failedRequestKind == .older }
        #expect(controller.timelineState.errorMessage == text(.unknown))
        controller.loadNewer()
        await waitUntilTimeline { controller.timelineState.failedRequestKind == .newer }
        #expect(controller.timelineState.errorMessage == text(.timedOut))
        controller.cancelAll()
        await supervisor.value
    }

    @Test func retryDispatchesToFailedOlderOrNewerOperation() async {
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [
                makeTimelineResponse(
                    [makeTimelineEdge("a")],
                    hasPreviousPage: true,
                    hasNextPage: true,
                    startCursor: "a",
                    endCursor: "a"
                )
            ]
        )
        let controller = TimelineFeedController(source: fixture.source)
        let supervisor = Task { @MainActor in await controller.supervise() }
        await waitUntilTimeline {
            controller.timelineState.edges.map(\.id) == ["a"] && !controller.timelineState.isLoading
        }

        controller.loadMore()
        await waitUntilTimeline {
            !controller.timelineState.isLoading && controller.timelineState.failedRequestKind == .older
        }
        fixture.olderResponse = makeTimelineResponse(
            [makeTimelineEdge("b")],
            hasNextPage: false,
            startCursor: "b",
            endCursor: "b"
        )
        controller.retry()
        await waitUntilTimeline {
            !controller.timelineState.isLoading && controller.timelineState.edges.map(\.id) == ["a", "b"]
        }
        #expect(fixture.olderCursors == ["a", "a"])
        #expect(fixture.refreshCounts.isEmpty)

        controller.loadNewer()
        await waitUntilTimeline {
            !controller.timelineState.isLoading && controller.timelineState.failedRequestKind == .newer
        }
        fixture.newerResponse = makeTimelineResponse(
            [makeTimelineEdge("new")],
            hasNextPage: false,
            startCursor: "new",
            endCursor: "new"
        )
        controller.retry()
        await waitUntilTimeline {
            !controller.timelineState.isLoading && controller.timelineState.edges.map(\.id) == ["new", "a", "b"]
        }
        #expect(fixture.newerCursors == ["a", "a"])
        #expect(fixture.refreshCounts.isEmpty)
        #expect(controller.timelineState.errorMessage == nil)
        #expect(controller.timelineState.failedRequestKind == nil)

        controller.cancelAll()
        await supervisor.value
    }

    @Test func retryDispatchesFailedRefreshAndTriggerRefreshOverridesOlderFailure() async {
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [
                makeTimelineResponse([makeTimelineEdge("a")], hasNextPage: true, startCursor: "a", endCursor: "a")
            ]
        )
        let controller = TimelineFeedController(source: fixture.source)
        let supervisor = Task { @MainActor in await controller.supervise() }
        await waitUntilTimeline {
            controller.timelineState.edges.map(\.id) == ["a"] && !controller.timelineState.isLoading
        }

        await controller.refresh()
        #expect(controller.timelineState.failedRequestKind == .refresh)
        fixture.refreshResponse = makeTimelineResponse(
            [makeTimelineEdge("refreshed")],
            hasNextPage: true,
            startCursor: "refreshed",
            endCursor: "refreshed"
        )
        controller.retry()
        await waitUntilTimeline {
            !controller.timelineState.isLoading && controller.timelineState.edges.map(\.id) == ["refreshed"]
        }
        #expect(fixture.refreshCounts == [20, 20])

        controller.loadMore()
        await waitUntilTimeline {
            !controller.timelineState.isLoading && controller.timelineState.failedRequestKind == .older
        }
        fixture.refreshResponse = makeTimelineResponse(
            [makeTimelineEdge("published"), makeTimelineEdge("refreshed")],
            hasNextPage: false,
            startCursor: "published",
            endCursor: "refreshed"
        )
        controller.triggerRefresh()
        await waitUntilTimeline {
            !controller.timelineState.isLoading
                && controller.timelineState.edges.map(\.id) == ["published", "refreshed"]
        }
        #expect(fixture.olderCursors == ["refreshed"])
        #expect(fixture.refreshCounts == [20, 20, 20])
        #expect(controller.timelineState.errorMessage == nil)
        #expect(controller.timelineState.failedRequestKind == nil)

        controller.cancelAll()
        await supervisor.value
    }
}

@MainActor
private final class TestClock {
    var now = Date(timeIntervalSince1970: 0)
}

@MainActor
@Suite("UX-5a: new posts")
struct TimelineNewPostsTests {
    private let clock = TestClock()

    private func makeFeed(
        newer: [TimelineFeedControllerFixture.Edge]
    ) -> (TimelineFeedController<TimelineFeedControllerFixture.Edge>, TimelineFeedControllerFixture) {
        let old = makeTimelineEdge("old")
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [makeTimelineResponse([old], hasNextPage: true, startCursor: "old", endCursor: "old")],
            newerResponse: makeTimelineResponse(newer, hasNextPage: true, startCursor: nil, endCursor: nil),
            refreshResponse: makeTimelineResponse(
                newer + [old], hasNextPage: true, startCursor: "top", endCursor: "old"
            )
        )
        let clock = clock
        return (TimelineFeedController(source: fixture.source, now: { clock.now }), fixture)
    }

    @Test("A stale feed offers new posts, keeps its rows, and shows them on request")
    func offersNewPosts() async {
        let (controller, fixture) = makeFeed(newer: [makeTimelineEdge("new")])
        let supervisor = Task { await controller.supervise() }
        await waitUntilTimeline { controller.timelineState.hasLoadedInitial && !controller.timelineState.isLoading }

        clock.now += TimelineStalenessPolicy.interval - 1
        await controller.checkForNewPosts()
        #expect(fixture.newerCursors.isEmpty, "The feed is still current")

        clock.now += 1
        await controller.checkForNewPosts()
        #expect(fixture.newerCursors == ["old"])
        #expect(controller.hasNewPosts)
        #expect(controller.visibleState.edges.map(\.id) == ["old"])
        #expect(fixture.refreshCounts.isEmpty)

        controller.scrollPositionID = "old"
        await controller.showNewPosts()
        #expect(controller.visibleState.edges.map(\.id) == ["new", "old"])
        #expect(controller.scrollPositionID == "new")
        #expect(!controller.hasNewPosts)
        controller.cancelAll()
        await supervisor.value
    }

    @Test("Nothing is offered when nothing is new, and the next check waits again")
    func nothingNew() async {
        let (controller, fixture) = makeFeed(newer: [])
        let supervisor = Task { await controller.supervise() }
        await waitUntilTimeline { controller.timelineState.hasLoadedInitial && !controller.timelineState.isLoading }
        clock.now += TimelineStalenessPolicy.interval
        await controller.checkForNewPosts()
        await controller.checkForNewPosts()
        #expect(!controller.hasNewPosts)
        #expect(fixture.newerCursors == ["old"])
        controller.cancelAll()
        await supervisor.value
    }

    @Test("A failed refresh keeps the offer and the reader's place")
    func failedRefresh() async {
        let (controller, fixture) = makeFeed(newer: [makeTimelineEdge("new")])
        let supervisor = Task { await controller.supervise() }
        await waitUntilTimeline { controller.timelineState.hasLoadedInitial && !controller.timelineState.isLoading }
        clock.now += TimelineStalenessPolicy.interval
        await controller.checkForNewPosts()
        fixture.refreshResponse = nil
        controller.scrollPositionID = "old"
        await controller.showNewPosts()
        #expect(controller.hasNewPosts)
        #expect(controller.scrollPositionID == "old")
        controller.cancelAll()
        await supervisor.value
    }
}

@MainActor
struct TimelineFeedSeedingTests {
    /// Answers with a post that the viewer has not shared. The viewer shares it
    /// while the request runs.
    @Test(arguments: [false, true])
    func onlyAnUncachedResponseThatIsNewerThanTheActionSeedsTheStore(isCached: Bool) async throws {
        let visibility = makeVisibility()
        let store = visibility.interactions
        func seed(shares: Int) -> PostInteractionSeed {
            PostInteractionSeed(
                postID: "a", actorID: "ada", viewerHasShared: false, viewerHasBookmarked: false,
                shares: shares, quotes: 0, replies: 0, reactions: 0
            )
        }
        store.seed(seed(shares: 1), generation: store.beginFetch())
        let entry = try #require(store.entry(forID: "a"))
        var shares = 5
        var sharesDuringRequest = true
        let page: () -> TimelineFeedResponse<String> = {
            if sharesDuringRequest, let ticket = store.begin(.share(true), on: "a") {
                store.commit(ticket, server: nil)
            }
            return TimelineFeedResponse(
                connection: TimelineFeedConnection(
                    edges: ["a"],
                    pageInfo: TimelinePageInfo(
                        hasPreviousPage: false, hasNextPage: false, startCursor: nil, endCursor: nil
                    )
                ),
                errorMessages: [],
                isCached: isCached
            )
        }
        let controller = TimelineFeedController(
            source: TimelineFeedSource<String>(
                fetchInitial: { receive in receive(page()) },
                fetchRefreshPage: { _ in page() },
                fetchOlder: { _ in page() },
                fetchNewer: { _ in page() },
                identifier: { $0 },
                cursor: { $0 },
                identity: { PostListItemIdentity(rowID: $0, postID: $0, displayedPostID: nil) },
                errorFallback: "",
                seed: { _ in seed(shares: shares) }
            ),
            visibility: visibility
        )
        let supervisor = Task { await controller.supervise() }
        await expectEventually { controller.timelineState.hasLoadedInitial && !controller.timelineState.isLoading }
        #expect(entry.viewerHasShared, "The response was requested before the action")
        #expect(entry.shares == 2)

        sharesDuringRequest = false
        shares = 9
        await controller.refresh()
        #expect(entry.shares == (isCached ? 2 : 9))
        controller.cancelAll()
        await supervisor.value
    }
}

private func makeTimelineEdge(
    _ id: String,
    displayedPostID: String? = nil
) -> TimelineFeedControllerFixture.Edge {
    TimelineFeedControllerFixture.Edge(id: id, cursor: id, displayedPostID: displayedPostID)
}

private func makeTimelineResponse(
    _ edges: [TimelineFeedControllerFixture.Edge],
    hasPreviousPage: Bool = false,
    hasNextPage: Bool,
    startCursor: String?,
    endCursor: String?,
    errorMessages: [String] = []
) -> TimelineFeedResponse<TimelineFeedControllerFixture.Edge> {
    TimelineFeedResponse(
        connection: TimelineFeedConnection(
            edges: edges,
            pageInfo: TimelinePageInfo(
                hasPreviousPage: hasPreviousPage,
                hasNextPage: hasNextPage,
                startCursor: startCursor,
                endCursor: endCursor
            )
        ),
        errorMessages: errorMessages
    )
}

private func postDeletedNotification(_ postID: String) -> Notification {
    Notification(name: .postContentDidChange, object: PostContentEvent.postDeleted(postID: postID))
}

@MainActor
private func waitUntilTimeline(
    _ condition: @MainActor () -> Bool,
    sourceLocation: SourceLocation = #_sourceLocation
) async {
    await expectEventually(condition, sourceLocation: sourceLocation)
}

@MainActor
private final class TimelineFeedControllerFixture {
    struct Edge: Equatable {
        let id: String
        let cursor: String
        let displayedPostID: String?

        init(id: String, cursor: String, displayedPostID: String? = nil) {
            self.id = id
            self.cursor = cursor
            self.displayedPostID = displayedPostID
        }
    }

    var initialResponses: [TimelineFeedResponse<Edge>]
    var olderResponse: TimelineFeedResponse<Edge>?
    var newerResponse: TimelineFeedResponse<Edge>?
    var refreshResponse: TimelineFeedResponse<Edge>?
    var onFetchInitial: (
        @MainActor (
            @escaping TimelineFeedSource<Edge>.InitialResponseHandler,
            [TimelineFeedResponse<Edge>]
        ) async throws -> Void
    )?
    var onFetchRefreshPage: (@MainActor (Int) async throws -> TimelineFeedResponse<Edge>)?
    var onFetchOlder: (@MainActor (String) async throws -> TimelineFeedResponse<Edge>)?
    var onFetchNewer: (@MainActor (String) async throws -> TimelineFeedResponse<Edge>)?
    private(set) var initialLoadCount = 0
    private(set) var olderCursors: [String] = []
    private(set) var newerCursors: [String] = []
    private(set) var refreshCounts: [Int] = []

    init(
        initialResponses: [TimelineFeedResponse<Edge>],
        olderResponse: TimelineFeedResponse<Edge>? = nil,
        newerResponse: TimelineFeedResponse<Edge>? = nil,
        refreshResponse: TimelineFeedResponse<Edge>? = nil,
        onFetchInitial: (
            @MainActor (
                @escaping TimelineFeedSource<Edge>.InitialResponseHandler,
                [TimelineFeedResponse<Edge>]
            ) async throws -> Void
        )? = nil,
        onFetchRefreshPage: (@MainActor (Int) async throws -> TimelineFeedResponse<Edge>)? = nil,
        onFetchOlder: (@MainActor (String) async throws -> TimelineFeedResponse<Edge>)? = nil,
        onFetchNewer: (@MainActor (String) async throws -> TimelineFeedResponse<Edge>)? = nil
    ) {
        self.initialResponses = initialResponses
        self.olderResponse = olderResponse
        self.newerResponse = newerResponse
        self.refreshResponse = refreshResponse
        self.onFetchInitial = onFetchInitial
        self.onFetchRefreshPage = onFetchRefreshPage
        self.onFetchOlder = onFetchOlder
        self.onFetchNewer = onFetchNewer
    }

    var source: TimelineFeedSource<Edge> {
        TimelineFeedSource(
            fetchInitial: { receive in
                self.initialLoadCount += 1
                if let onFetchInitial = self.onFetchInitial {
                    try await onFetchInitial(receive, self.initialResponses)
                } else {
                    self.initialResponses.forEach(receive)
                }
            },
            fetchRefreshPage: { count in
                self.refreshCounts.append(count)
                if let onFetchRefreshPage = self.onFetchRefreshPage {
                    return try await onFetchRefreshPage(count)
                }
                return try self.response(self.refreshResponse)
            },
            fetchOlder: { cursor in
                self.olderCursors.append(cursor)
                if let onFetchOlder = self.onFetchOlder {
                    return try await onFetchOlder(cursor)
                }
                return try self.response(self.olderResponse)
            },
            fetchNewer: { cursor in
                self.newerCursors.append(cursor)
                if let onFetchNewer = self.onFetchNewer {
                    return try await onFetchNewer(cursor)
                }
                return try self.response(self.newerResponse)
            },
            identifier: \.id,
            cursor: \.cursor,
            identity: { PostListItemIdentity(rowID: $0.id, postID: $0.id, displayedPostID: $0.displayedPostID) },
            errorFallback: "Timeline unavailable"
        )
    }

    private func response(_ response: TimelineFeedResponse<Edge>?) throws -> TimelineFeedResponse<Edge> {
        guard let response else { throw TimelineFeedControllerFixtureError.missingResponse }
        return response
    }
}

private enum TimelineFeedControllerFixtureError: LocalizedError {
    case missingResponse

    var errorDescription: String? {
        "Missing timeline fixture response"
    }
}

@MainActor
private final class AsyncGate {
    private var continuation: CheckedContinuation<Void, Never>?
    private(set) var isWaiting = false

    func wait() async {
        isWaiting = true
        await withCheckedContinuation { continuation in
            MainActor.assumeIsolated {
                self.continuation = continuation
            }
        }
        isWaiting = false
    }

    func release() {
        let pending = continuation
        continuation = nil
        pending?.resume()
    }
}

@MainActor
struct TimelineFilteredPaginationTests {
    // F11: a newer page whose rows are all filtered still advances the newer continuation.
    @Test func fullyFilteredNewerPageAdvancesNewerContinuation() async {
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [
                makeTimelineResponse(
                    [makeTimelineEdge("a")],
                    hasPreviousPage: true,
                    hasNextPage: false,
                    startCursor: "a",
                    endCursor: "a"
                )
            ],
            newerResponse: makeTimelineResponse(
                [makeTimelineEdge("gone")],
                hasPreviousPage: true,
                hasNextPage: true,
                startCursor: "gone",
                endCursor: "gone"
            )
        )
        let controller = TimelineFeedController(source: fixture.source)
        controller.handlePostContentNotification(postDeletedNotification("gone"))
        let supervisor = Task { @MainActor in await controller.supervise() }
        await waitUntilTimeline {
            controller.timelineState.edges.map(\.id) == ["a"] && !controller.timelineState.isLoading
        }

        controller.loadNewer()
        await waitUntilTimeline { fixture.newerCursors == ["a"] && !controller.timelineState.isLoading }

        #expect(controller.timelineState.edges.map(\.id) == ["a"])
        #expect(controller.timelineState.hasPreviousPage)
        #expect(controller.timelineState.pendingNewerCursor == "gone")
        #expect(controller.timelineState.canLoadNewer)

        fixture.newerResponse = makeTimelineResponse(
            [makeTimelineEdge("new")],
            hasPreviousPage: false,
            hasNextPage: true,
            startCursor: "new",
            endCursor: "new"
        )
        controller.loadNewer()
        await waitUntilTimeline { controller.timelineState.edges.map(\.id) == ["new", "a"] }
        #expect(fixture.newerCursors == ["a", "gone"])
        #expect(!controller.timelineState.hasPreviousPage)

        controller.cancelAll()
        await supervisor.value
    }

    // F11: a genuinely empty server page still ends the newer continuation.
    @Test func emptyServerNewerPageEndsNewerContinuation() async {
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [
                makeTimelineResponse(
                    [makeTimelineEdge("a")],
                    hasPreviousPage: true,
                    hasNextPage: false,
                    startCursor: "a",
                    endCursor: "a"
                )
            ],
            newerResponse: makeTimelineResponse(
                [],
                hasPreviousPage: true,
                hasNextPage: true,
                startCursor: "later",
                endCursor: "later"
            )
        )
        let controller = TimelineFeedController(source: fixture.source)
        let supervisor = Task { @MainActor in await controller.supervise() }
        await waitUntilTimeline {
            controller.timelineState.edges.map(\.id) == ["a"] && !controller.timelineState.isLoading
        }

        controller.loadNewer()
        await waitUntilTimeline { fixture.newerCursors == ["a"] && !controller.timelineState.isLoading }

        #expect(!controller.timelineState.hasPreviousPage)
        #expect(controller.timelineState.pendingNewerCursor == nil)
        controller.cancelAll()
        await supervisor.value
    }

    // F12: a fully filtered first page with a next cursor fetches onward instead of showing empty.
    @Test func fullyFilteredFirstPageContinuesToNextPage() async {
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [
                makeTimelineResponse(
                    [makeTimelineEdge("gone")],
                    hasNextPage: true,
                    startCursor: "gone",
                    endCursor: "gone"
                )
            ],
            olderResponse: makeTimelineResponse(
                [makeTimelineEdge("b")],
                hasNextPage: false,
                startCursor: "b",
                endCursor: "b"
            )
        )
        let controller = TimelineFeedController(source: fixture.source)
        controller.handlePostContentNotification(postDeletedNotification("gone"))
        let supervisor = Task { @MainActor in await controller.supervise() }

        await waitUntilTimeline {
            controller.timelineState.edges.map(\.id) == ["b"] && !controller.timelineState.isLoading
        }

        #expect(fixture.olderCursors == ["gone"])
        #expect(TimelineFeedPresentationState(timelineState: controller.timelineState).phase == .content)
        controller.cancelAll()
        await supervisor.value
    }

    // F12: the continuation stops once a page makes no progress, then the empty state shows.
    @Test func fullyFilteredContinuationStopsWhenPagesStopProgressing() async {
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [
                makeTimelineResponse(
                    [makeTimelineEdge("gone-1")],
                    hasNextPage: true,
                    startCursor: "gone-1",
                    endCursor: "gone-1"
                )
            ],
            // Every older page holds only a deleted row and ends at the same cursor.
            olderResponse: makeTimelineResponse(
                [makeTimelineEdge("gone-2")],
                hasNextPage: true,
                startCursor: "gone-2",
                endCursor: "gone-2"
            )
        )
        let controller = TimelineFeedController(source: fixture.source)
        controller.handlePostContentNotification(postDeletedNotification("gone-1"))
        controller.handlePostContentNotification(postDeletedNotification("gone-2"))
        let supervisor = Task { @MainActor in await controller.supervise() }

        await waitUntilTimeline {
            fixture.olderCursors == ["gone-1", "gone-2"] && !controller.timelineState.isLoading
        }
        await runQueuedMainActorWork()

        #expect(fixture.olderCursors == ["gone-1", "gone-2"])
        #expect(controller.timelineState.edges.isEmpty)
        #expect(controller.timelineState.isOlderPaginationStalled)
        #expect(!controller.timelineState.needsFilteredContinuation)
        #expect(TimelineFeedPresentationState(timelineState: controller.timelineState).phase == .empty)
        controller.cancelAll()
        await supervisor.value
    }

    // R4: a filtered continuation cancelled by disappearance resumes on the next appearance.
    // The initial fetch already succeeded, so it must not gate the continuation.
    @Test func cancelledFilteredContinuationResumesOnNextSupervision() async {
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [
                makeTimelineResponse(
                    [makeTimelineEdge("gone")],
                    hasNextPage: true,
                    startCursor: "gone",
                    endCursor: "gone"
                )
            ],
            olderResponse: makeTimelineResponse(
                [makeTimelineEdge("kept")],
                hasNextPage: false,
                startCursor: "kept",
                endCursor: "kept"
            )
        )
        // The first continuation request suspends until its task is cancelled.
        fixture.onFetchOlder = { [unowned fixture] _ in
            fixture.onFetchOlder = nil
            try await Task.sleep(for: .seconds(60))
            Issue.record("The first continuation request must end by cancellation")
            throw CancellationError()
        }
        let controller = TimelineFeedController(source: fixture.source)
        controller.handlePostContentNotification(postDeletedNotification("gone"))

        let firstAppearance = Task { @MainActor in await controller.supervise() }
        await waitUntilTimeline { fixture.olderCursors == ["gone"] }
        controller.cancelAll()
        await firstAppearance.value
        #expect(controller.timelineState.edges.isEmpty)
        #expect(controller.timelineState.hasLoadedInitial)

        let secondAppearance = Task { @MainActor in await controller.supervise() }
        await waitUntilTimeline {
            controller.timelineState.edges.map(\.id) == ["kept"] && !controller.timelineState.isLoading
        }

        #expect(fixture.initialLoadCount == 1)
        #expect(fixture.olderCursors == ["gone", "gone"])
        controller.cancelAll()
        await secondAppearance.value
    }

    // F13: an older page of known rows with the same cursor stops automatic load-more until Retry.
    @Test func nonAdvancingOlderPageStopsAutomaticLoadMoreUntilRetry() async {
        let fixture = TimelineFeedControllerFixture(
            initialResponses: [
                makeTimelineResponse([makeTimelineEdge("a")], hasNextPage: true, startCursor: "a", endCursor: "a")
            ],
            olderResponse: makeTimelineResponse(
                [makeTimelineEdge("a")],
                hasNextPage: true,
                startCursor: "a",
                endCursor: "a"
            )
        )
        let controller = TimelineFeedController(source: fixture.source)
        let supervisor = Task { @MainActor in await controller.supervise() }
        await waitUntilTimeline {
            controller.timelineState.edges.map(\.id) == ["a"] && !controller.timelineState.isLoading
        }

        var trigger = TimelineLoadMoreTriggerState()
        let firstTrigger = trigger.rowDidAppear(
            rowID: "a",
            lastRowID: "a",
            canLoadMore: controller.timelineState.canLoadMore,
            failedRequestKind: controller.timelineState.failedRequestKind
        )
        #expect(firstTrigger)
        controller.loadMore()
        await waitUntilTimeline { fixture.olderCursors == ["a"] && !controller.timelineState.isLoading }

        let state = controller.timelineState
        #expect(state.isOlderPaginationStalled)
        #expect(state.failedRequestKind == .older)
        #expect(state.errorMessage != nil)
        #expect(state.canLoadMore)
        // The canLoadMore transition and the visible bottom row must not refire the same page.
        #expect(
            !trigger.shouldAutoTriggerOnCanLoadMoreChange(
                lastRowID: "a",
                canLoadMore: state.canLoadMore,
                failedRequestKind: controller.timelineState.failedRequestKind
            )
        )
        trigger.rowDidDisappear(rowID: "a")
        let bounceTrigger = trigger.rowDidAppear(
            rowID: "a",
            lastRowID: "a",
            canLoadMore: state.canLoadMore,
            failedRequestKind: state.failedRequestKind
        )
        #expect(!bounceTrigger)
        #expect(TimelineFeedPresentationState(timelineState: state).inlineErrorMessage != nil)

        fixture.olderResponse = makeTimelineResponse(
            [makeTimelineEdge("b")],
            hasNextPage: false,
            startCursor: "b",
            endCursor: "b"
        )
        controller.retry()
        await waitUntilTimeline { controller.timelineState.edges.map(\.id) == ["a", "b"] }
        #expect(fixture.olderCursors == ["a", "a"])
        #expect(!controller.timelineState.isOlderPaginationStalled)
        #expect(controller.timelineState.errorMessage == nil)
        controller.cancelAll()
        await supervisor.value
    }
}
