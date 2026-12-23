import Apollo
import Foundation
@testable import HackersPub
import Testing

@MainActor
@Suite("Profile loading")
struct ActorProfileLoadingTests {
    private static let profileQuery = HackersPub.ActorByHandleQuery.operationName
    private static let notesQuery = HackersPub.ActorNotesQuery.operationName
    private static let articlesQuery = HackersPub.ActorArticlesQuery.operationName

    private let visibility = makeVisibility()

    private func profile(
        _ posts: [String],
        end: String? = nil,
        id: String = "bob",
        name: String = "Bob",
        follow: String = "NONE"
    ) -> String {
        """
        {"actorByHandle": {"__typename": "Actor", "id": "\(id)", "handle": "@bob@example.com", "isViewer": false,
          "name": "\(name)", "rawName": "\(name)", "bio": null, "avatarUrl": "https://example.com/bob.webp",
          "viewerFollowState": "\(follow)", "viewerFollows": false, "followsViewer": false, "viewerBlocks": false,
          "url": null, "fields": [], "account": null,
          "followers": {"__typename": "ActorFollowersConnection", "totalCount": 0},
          "followees": {"__typename": "ActorFolloweesConnection", "totalCount": 0},
          "posts": \(PostJSON.connection(posts, end: end))}}
        """
    }

    private func list(_ field: String, _ posts: [String], end: String? = nil) -> String {
        """
        {"actorByHandle": {"__typename": "Actor", "id": "bob", "\(field)": \(PostJSON.connection(posts, end: end))}}
        """
    }

    private func makeModel(
        _ initial: String,
        _ answers: [String: [StubNetworkTransport.Answer]]
    ) async throws -> (ActorProfileModel, StubNetworkTransport) {
        let data = try await HackersPub.ActorByHandleQuery.Data(data: PostJSON.object(initial))
        let transport = StubNetworkTransport(answers)
        let model = try ActorProfileModel(
            actor: #require(data.actorByHandle),
            client: transport.makeClient(),
            visibility: visibility
        )
        return (model, transport)
    }

    private func ids(_ model: ActorProfileModel, _ tab: ActorProfileTab = .posts) -> [String] {
        model.visiblePosts(for: tab).map(\.id)
    }

    @Test("The profile's own first page needs no request, and paging continues after it")
    func firstPageIsReused() async throws {
        let (model, transport) = try await makeModel(
            profile([PostJSON.note("a")], end: "a-end"),
            [Self.profileQuery: [.failure(URLError(.timedOut)), .data(profile([PostJSON.note("a"), PostJSON.note("b")]))]]
        )
        #expect(ids(model) == ["a"])
        await model.posts.loadIfNeeded()
        #expect(transport.requests.isEmpty)

        model.posts.loader.lastRowAppeared()
        await expectEventually { model.posts.loader.phase != .loading(.after("a-end")) }
        #expect(ids(model) == ["a"])
        model.posts.loader.retry()
        await expectEventually { ids(model) == ["a", "b"] }
        #expect(transport.requests.map(\.after) == ["a-end", "a-end"], "Retry repeats the failed page")
        #expect(model.posts.loader.phase == .exhausted)
    }

    @Test("A refresh puts new posts on top, updates the header and keeps older rows")
    func refreshMerges() async throws {
        let (model, transport) = try await makeModel(
            profile([PostJSON.note("b"), PostJSON.note("c")], end: "c-end"),
            [Self.profileQuery: [
                .data(profile([PostJSON.note("d")])),
                .data(profile(
                    [PostJSON.note("a"), PostJSON.note("b")],
                    end: "b-end",
                    name: "Robert",
                    follow: "PENDING"
                ))
            ]]
        )
        await model.posts.loadIfNeeded()
        model.posts.loader.lastRowAppeared()
        await expectEventually { ids(model) == ["b", "c", "d"] }

        await model.refresh(.posts)
        #expect(ids(model) == ["a", "b", "c", "d"])
        #expect(model.actor.name == "Robert")
        #expect(model.relationship.snapshot.primaryAction == .cancelRequest)
        #expect(model.posts.loader.phase == .exhausted, "Paging goes on below the kept rows")
        #expect(transport.requests.map(\.after) == ["c-end", nil])
    }

    @Test("BUG-15q: a profile reached through another domain keeps working under its canonical handle")
    func aliasedHandle() async throws {
        let (model, _) = try await makeModel(
            profile([PostJSON.note("a")]),
            [Self.profileQuery: [.data(profile([PostJSON.note("b"), PostJSON.note("a")])
                .replacing("@bob@example.com", with: "@bob@alias.example"))]]
        )
        await model.posts.loadIfNeeded()
        await model.refresh(.posts)
        #expect(ids(model) == ["b", "a"])
        #expect(model.actor.handle == "@bob@alias.example")
    }

    @Test("A refresh updates the counts of posts that are already known")
    func refreshUpdatesCounts() async throws {
        let (model, _) = try await makeModel(
            profile([PostJSON.note("a")]),
            [Self.profileQuery: [.data(profile([PostJSON.note("a").replacing(/"shares": \d+/, with: "\"shares\": 41")]))]]
        )
        let entry = visibility.interactions.entry(for: PostInteractionSeed(
            postID: "a", actorID: "ada", viewerHasShared: false, viewerHasBookmarked: false,
            shares: 1, quotes: 0, replies: 0, reactions: 0
        ))
        await model.posts.loadIfNeeded()
        await model.refresh(.posts)
        #expect(entry.shares == 41)
    }

    @Test("A first page that does not reach the loaded rows replaces them")
    func disjointRefreshReplaces() async throws {
        let (model, _) = try await makeModel(
            profile([PostJSON.note("old")], end: "old-end"),
            [Self.profileQuery: [.data(profile([PostJSON.note("new")], end: "new-end"))]]
        )
        await model.posts.loadIfNeeded()
        await model.refresh(.posts)
        #expect(ids(model) == ["new"], "Keeping the old row would hide a hole")
        model.posts.loader.lastRowAppeared()
        #expect(model.posts.loader.phase == .loading(.after("new-end")))
    }

    @Test("Notes and articles load on their own and keep their rows when a refresh fails")
    func supplementalTabs() async throws {
        let (model, transport) = try await makeModel(profile([]), [
            Self.profileQuery: [.data(profile([]))],
            Self.notesQuery: [.data(list("notes", [PostJSON.note("n")])), .failure(URLError(.notConnectedToInternet))],
            Self.articlesQuery: [.data(list("articles", [PostJSON.note("x")]))]
        ])
        await model.notes.loadIfNeeded()
        await model.notes.loadIfNeeded()
        await model.articles.loadIfNeeded()
        #expect(ids(model, .notes) == ["n"])
        #expect(ids(model, .articles) == ["x"])
        #expect(transport.requests.map(\.operation) == [Self.notesQuery, Self.articlesQuery])

        await model.refresh(.notes)
        #expect(ids(model, .notes) == ["n"])
        #expect(model.notes.loader.refreshError?.category == .offline)
        #expect(model.articles.loader.refreshError == nil)
    }

    @Test("Another actor's posts are refused")
    func actorMismatch() async throws {
        let (model, _) = try await makeModel(
            profile([PostJSON.note("a")]),
            [Self.profileQuery: [.data(profile([PostJSON.note("z")], id: "impostor"))]]
        )
        await model.posts.loadIfNeeded()
        await model.refresh(.posts)
        #expect(ids(model) == ["a"])
        #expect(model.actor.id == "bob")
        #expect(model.posts.loader.refreshError?.category == .notFound)
    }

    @Test("Deleted posts and boosts of them go away and do not come back with a later page")
    func deletedPosts() async throws {
        let boost = PostJSON.boost("boost", by: "bob", of: (id: "gone", author: "ada"))
        let (model, _) = try await makeModel(
            profile([PostJSON.note("a")], end: "a-end"),
            [Self.profileQuery: [.data(profile([PostJSON.note("gone"), boost, PostJSON.note("b")]))]]
        )
        await model.posts.loadIfNeeded()
        model.posts.loader.lastRowAppeared()
        await expectEventually { ids(model) == ["a", "gone", "boost", "b"] }
        visibility.delete("gone")
        #expect(ids(model) == ["a", "b"])
        await model.refresh(.posts)
        #expect(ids(model) == ["b"])
    }

    @Test("A blocked actor's profile still lists their posts, but not other blocked actors")
    func blockedProfile() async throws {
        let (model, _) = try await makeModel(
            profile([
                PostJSON.note("own", by: "bob"),
                PostJSON.boost("boost", by: "bob", of: (id: "original", author: "carol"))
            ]),
            [:]
        )
        visibility.block("bob")
        #expect(ids(model) == ["own", "boost"])
        visibility.block("carol")
        #expect(ids(model) == ["own"])
    }

    @Test("A failed relationship action can be shown and repeated")
    func relationshipFailure() async throws {
        let (model, _) = try await makeModel(profile([]), [:])
        model.start(.follow)
        await expectEventually { model.relationshipFailure?.action == .follow }
        #expect(model.relationship.snapshot.primaryAction == .follow)
        model.start(.follow)
        #expect(model.relationshipFailure == nil)
        await expectEventually { model.relationshipFailure != nil }
    }
}
