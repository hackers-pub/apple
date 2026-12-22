import Apollo
import Foundation
@testable import HackersPub
import Testing

@MainActor
@Suite("News lists")
struct NewsFeedControllerTests {
    private static let storiesQuery = HackersPub.NewsStoriesQuery.operationName
    private static let detailQuery = HackersPub.NewsStoryDetailQuery.operationName

    private func stories(_ ids: [String], end: String? = nil, moderator: Bool = false) -> StubNetworkTransport.Answer {
        let nodes = ids.map { id in
            """
            {"__typename": "PostLink", "id": "\(id)", "uuid": "\(id)", "url": "https://example.com/\(id)",
             "title": null, "siteName": null, "description": null, "discussionCount": 0, "latestActivity": null,
             "penalty": "NONE", "image": null}
            """
        }
        return .data("""
        {"viewer": {"__typename": "Account", "id": "viewer", "moderator": \(moderator)},
         "newsStories": \(PostJSON.connection(nodes, end: end))}
        """)
    }

    private func detail(_ posts: [String], end: String? = nil) -> StubNetworkTransport.Answer {
        .data("""
        {"newsStory": {"__typename": "PostLink", "id": "story", "uuid": "story", "url": "https://example.com/story",
          "title": null, "siteName": null, "description": null, "discussionCount": 0, "firstShared": null,
          "latestActivity": null, "image": null,
          "sourceBreakdown": {"__typename": "NewsSourceBreakdown", "local": 0, "remote": 0, "bluesky": 0},
          "sharingPosts": \(PostJSON.connection(posts, end: end))}}
        """)
    }

    private func ids(_ feed: NewsFeedController) -> [String] {
        feed.stories.rows.map(\.node.id)
    }

    @Test("A failed next page keeps the rows, and retry repeats that page")
    func pageFailure() async {
        let transport = StubNetworkTransport([Self.storiesQuery: [
            stories(["a"], end: "a-end", moderator: true), .failure(URLError(.timedOut)), stories(["a", "b"])
        ]])
        let feed = NewsFeedController(client: transport.makeClient())
        await feed.stories.loadIfNeeded()
        #expect(feed.moderation.isModerator)

        feed.stories.loader.lastRowAppeared()
        await expectEventually { feed.stories.loader.phase != .loading(.after("a-end")) }
        #expect(ids(feed) == ["a"])
        feed.stories.loader.retry()
        await expectEventually { ids(feed) == ["a", "b"] }
        #expect(transport.requests.map(\.after) == [nil, "a-end", "a-end"])
    }

    @Test("Another sort order drops the rows, the cursor and the request that is running")
    func sortSwitch() async {
        let transport = StubNetworkTransport([Self.storiesQuery: [
            stories(["popular"], end: "popular-end"), stories(["late"]), stories(["newest"])
        ]])
        let feed = NewsFeedController(client: transport.makeClient())
        await feed.stories.loadIfNeeded()
        feed.stories.loader.lastRowAppeared()
        await expectEventually { transport.requests.count == 2 }

        feed.selectedSort = .newest
        #expect(ids(feed).isEmpty)
        #expect(feed.stories.loader.phase == .idle)
        await feed.stories.loadIfNeeded()
        await runQueuedMainActorWork()
        #expect(ids(feed) == ["newest"])
        #expect(transport.requests.map(\.after) == [nil, "popular-end", nil])
    }

    @Test("L10N-3: a failed penalty shows no server text, and retry repeats it")
    func penaltyFailure() async {
        let transport = StubNetworkTransport([
            Self.storiesQuery: [stories(["a"], moderator: true)],
            HackersPub.SetNewsScorePenaltyMutation.operationName: [
                .errors([GraphQLError(["message": "relation \"penalty\" does not exist"])]),
                .data(#"{"setNewsScorePenalty": {"__typename": "NotAuthorizedError", "notAuthorized": ""}}"#)
            ]
        ])
        let feed = NewsFeedController(client: transport.makeClient())
        await feed.stories.loadIfNeeded()
        await feed.setPenalty(.bury, for: "a")
        #expect(feed.moderation.error?.canRetry == true)
        #expect(feed.moderation.error?.message == UserFacingError(category: .unknown, context: .news).localizedDescription)

        await feed.retryPenalty()
        #expect(feed.moderation.error == .notAuthorized)
        #expect(!feed.moderation.isModerator)
        #expect(transport.requests.count == 3)
    }

    @Test("A failed request is not a missing story")
    func detailFailureAndNotFound() async {
        let transport = StubNetworkTransport([Self.detailQuery: [
            .errors([GraphQLError(["message": "internal"])]), .data(#"{"newsStory": null}"#)
        ]])
        let detail = NewsStoryDetailController(
            storyID: "story",
            client: transport.makeClient(),
            visibility: makeVisibility()
        )
        await detail.discussion.loadIfNeeded()
        #expect(!detail.isNotFound)
        #expect(detail.discussion.loader.refreshError != nil)
        await detail.discussion.loadIfNeeded()
        #expect(detail.isNotFound)
    }

    @Test("Deleted posts leave the discussion, and a failed refresh keeps the rest")
    func detailRows() async {
        let visibility = makeVisibility()
        let detail = NewsStoryDetailController(
            storyID: "story",
            client: StubNetworkTransport([Self.detailQuery: [
                detail([PostJSON.note("a"), PostJSON.note("b", by: "carol")], end: "b-end"),
                detail([PostJSON.note("c")]),
                .failure(URLError(.timedOut))
            ]]).makeClient(),
            visibility: visibility
        )
        await detail.discussion.loadIfNeeded()
        visibility.delete("a")
        visibility.block("carol")
        #expect(detail.visiblePosts.isEmpty)
        #expect(detail.discussion.loader.phase != .exhausted, "The footer still asks for more")

        detail.discussion.loader.lastRowAppeared()
        await expectEventually { detail.visiblePosts.map(\.id) == ["c"] }
        await detail.discussion.refresh()
        #expect(detail.story?.id == "story")
        #expect(detail.visiblePosts.map(\.id) == ["c"])
    }
}
