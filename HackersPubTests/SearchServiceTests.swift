import Apollo
import Foundation
@testable import HackersPub
import Testing

@MainActor
struct SearchServiceTests {
    #if DEBUG
        @Test func uiTestSearchStubReplacesEveryLiveNetworkOperation() async throws {
            let liveNetwork = SearchNetworkSpy()
            let network = SearchNetwork.configured(
                arguments: ["-com.hackerspub.ui-test.search-stub"],
                live: liveNetwork.makeNetwork()
            )
            let service = SearchService(network: network)

            let results = try await service.search(query: "fixture")

            #expect(results.posts.map(\.id) == ["resolved-post-ui-test-post"])
            #expect(results.relatedActors.map(\.id) == ["actor-ui-test-actor"])
            #expect(liveNetwork.postQueries.isEmpty)
            #expect(liveNetwork.actorQueries.isEmpty)
            #expect(liveNetwork.objectQueries.isEmpty)
            #expect(liveNetwork.postURLQueries.isEmpty)
        }
    #endif

    @Test func relatedActorsComeFromReturnedPostsWithoutPerPostActorRequests() async throws {
        let postMatches = (0 ..< 20).map { index in
            SearchPostMatch(
                result: .resolvedPost(id: "post-\(index)", url: "https://example.com/posts/\(index)"),
                actor: SearchActor(
                    id: "actor-\(index)",
                    name: "Actor \(index)",
                    handle: "@actor\(index)@example.com",
                    avatarURL: "https://example.com/avatars/\(index).png"
                )
            )
        }
        let network = SearchNetworkSpy(posts: postMatches)
        let service = SearchService(network: network.makeNetwork())

        let results = try await service.search(query: "swift")

        #expect(network.postQueries == ["swift"])
        #expect(network.actorQueries == ["swift"])
        #expect(network.objectQueries == ["swift"])
        #expect(network.postURLQueries.isEmpty)
        #expect(results.relatedActors.count == 20)
        #expect(results.sectionFailures.isEmpty)
    }

    @Test func searchReportsWhereMorePostsStartAndPagesFromThere() async throws {
        let network = SearchNetworkSpy()
        let service = SearchService(network: network.makeNetwork())
        #expect(try await service.search(query: "swift").nextPostsCursor == "next")
        _ = try await service.morePosts(query: "swift", after: "next")
        #expect(network.postCursors == [nil, "next"])
    }

    @Test("BUG-7: every search request asks the network before the cache")
    func liveSearchIsNetworkFirst() async throws {
        let transport = StubNetworkTransport([
            HackersPub.SearchPostQuery.operationName: [
                .data(#"{"searchPost": \#(PostJSON.connection([PostJSON.note("a")], end: "a-end"))}"#)
            ],
            HackersPub.SearchActorsByHandleQuery.operationName: [.data(#"{"searchActorsByHandle": []}"#)],
            HackersPub.SearchObjectQuery.operationName: [.data(#"{"searchObject": null}"#)],
            HackersPub.PostByUrlQuery.operationName: [.data(#"{"postByUrl": null}"#)]
        ])
        let network = SearchNetwork.live(client: transport.makeClient(), visibility: makeVisibility())

        let page = try await network.searchPosts("swift", "cursor")
        _ = try await network.searchActors("swift")
        _ = try await network.searchObjectURL("swift")
        _ = try await network.resolvePostID("https://example.com")

        #expect(page.matches.map(\.postID) == ["a"])
        #expect(page.endCursor == "a-end")
        #expect(transport.requests.count == 4)
        #expect(transport.requests.first?.after == "cursor")
        #expect(transport.requests.allSatisfy { $0.behavior == .NetworkFirst })
    }

    @Test("A search updates known posts, but not from the offline cache")
    func searchSeedsTheStore() async throws {
        let visibility = makeVisibility()
        let name = HackersPub.SearchPostQuery.operationName
        func page(shares: Int) -> StubNetworkTransport.Answer {
            let post = PostJSON.note("a").replacing(/"shares": \d+/, with: "\"shares\": \(shares)")
            return .data(#"{"searchPost": \#(PostJSON.connection([post]))}"#)
        }
        let network = SearchNetwork.live(
            client: StubNetworkTransport([name: [page(shares: 5), page(shares: 7)]]).makeClient(),
            visibility: visibility
        )
        _ = try await network.searchPosts("swift", nil)
        let entry = try #require(visibility.interactions.entry(forID: "a"))
        #expect(entry.shares == 5)
        _ = try await network.searchPosts("swift", nil)
        #expect(entry.shares == 7)

        let cached = SearchNetwork.live(
            client: StubNetworkTransport([name: [page(shares: 1)]], isCached: true).makeClient(),
            visibility: visibility
        )
        #expect(try await cached.searchPosts("swift", nil).matches.count == 1)
        #expect(entry.shares == 7)
    }

    @Test func objectURLUsesAtMostOnePostByURLResolution() async throws {
        let url = "https://remote.example/posts/one"
        let network = SearchNetworkSpy(objectURL: url, postID: "resolved-post")
        let service = SearchService(network: network.makeNetwork())

        let results = try await service.search(query: url)

        #expect(network.postURLQueries == [url])
        #expect(results.posts.map(\.id) == ["resolved-post-resolved-post"])
    }

    @Test func resolvedPostUsesCanonicalIdentityToAvoidDuplicatingAnInBandPost() async throws {
        let directPost = SearchPostMatch(
            result: .resolvedPost(id: "rendered-direct-post", url: "https://example.com/posts/shared"),
            actor: SearchActor(
                id: "actor",
                name: "Actor",
                handle: "@actor@example.com",
                avatarURL: "https://example.com/avatar.png"
            ),
            postID: "shared-post"
        )
        let laterPost = SearchPostMatch(
            result: .resolvedPost(id: "rendered-later-post", url: "https://example.com/posts/later"),
            actor: SearchActor(
                id: "later-actor",
                name: "Later actor",
                handle: "@later@example.com",
                avatarURL: "https://example.com/later-avatar.png"
            ),
            postID: "later-post"
        )
        let network = SearchNetworkSpy(
            posts: [directPost, laterPost],
            objectURL: "https://example.com/posts/shared",
            postID: "shared-post"
        )
        let service = SearchService(network: network.makeNetwork())

        let results = try await service.search(query: "shared")

        #expect(results.posts.map(\.id) == [
            "resolved-post-rendered-direct-post",
            "resolved-post-rendered-later-post"
        ])
        #expect(network.postURLQueries == ["https://example.com/posts/shared"])
    }

    @Test func actorSearchFailureKeepsSuccessfulPostResultsAndMarksOnlyAccounts() async throws {
        let post = SearchPostMatch(
            result: .resolvedPost(id: "post", url: "https://example.com/posts/post"),
            actor: SearchActor(
                id: "actor",
                name: "Actor",
                handle: "@actor@example.com",
                avatarURL: "https://example.com/avatar.png"
            )
        )
        let network = SearchNetworkSpy(posts: [post], actorError: URLError(.notConnectedToInternet))
        let service = SearchService(network: network.makeNetwork())

        let results = try await service.search(query: "swift")

        #expect(results.posts.map(\.id) == ["resolved-post-post"])
        #expect(results.relatedActors.map(\.id) == ["actor-actor"])
        #expect(results.sectionFailures[.accounts]
            == UserFacingError(category: .offline, context: .search).localizedDescription)
        #expect(results.sectionFailures[.posts] == nil)
    }

    @Test func guestSearchSkipsUnavailableActorEnrichmentAndKeepsPostResults() async throws {
        let post = SearchPostMatch(
            result: .resolvedPost(id: "post", url: "https://example.com/posts/post"),
            actor: SearchActor(
                id: "actor",
                name: "Actor",
                handle: "@actor@example.com",
                avatarURL: "https://example.com/avatar.png"
            )
        )
        let network = SearchNetworkSpy(
            posts: [post],
            objectURL: "https://hackers.pub/@missing",
            actorError: SearchServiceFailure.offline,
            canSearchActors: false
        )
        let service = SearchService(network: network.makeNetwork())

        let results = try await service.search(query: "missing")

        #expect(network.actorQueries.isEmpty)
        #expect(results.posts.map(\.id) == ["resolved-post-post"])
        #expect(results.relatedActors.map(\.id) == ["actor-actor"])
        #expect(results.directActors.isEmpty)
        #expect(results.sectionFailures[.accounts] == nil)
    }

    @Test func authenticatedSearchUsesActorEnrichmentForDirectAndResolvedProfiles() async throws {
        let actor = SearchActor(
            id: "actor",
            name: "Actor",
            handle: "@actor@example.com",
            avatarURL: "https://example.com/avatar.png"
        )
        let network = SearchNetworkSpy(
            directActors: [actor],
            objectURL: "https://hackers.pub/@actor@example.com"
        )
        let service = SearchService(network: network.makeNetwork())

        let results = try await service.search(query: "actor")

        #expect(Set(network.actorQueries) == ["actor", "actor@example.com"])
        #expect(results.directActors.map(\.id) == ["actor-actor"])
        #expect(results.sectionFailures[.accounts] == nil)
    }

    @Test func guestCancellationDoesNotStartActorEnrichmentBeforeLatePostsComplete() async {
        let network = SuspendedGuestSearchNetwork()
        let service = SearchService(network: network.makeNetwork())

        let search = Task {
            try await service.search(query: "guest")
        }
        let didStart = await network.waitForPostRequest()
        #expect(didStart)
        guard didStart else {
            search.cancel()
            network.cancelPosts()
            _ = try? await search.value
            return
        }
        search.cancel()
        network.completePosts()

        var wasCancelled = false
        do {
            _ = try await search.value
        } catch is CancellationError {
            wasCancelled = true
        } catch {
            Issue.record("Expected cancellation, received \(error)")
        }

        #expect(wasCancelled)
        #expect(network.actorQueries.isEmpty)
    }
}

@MainActor
private final class SearchNetworkSpy {
    private let posts: [SearchPostMatch]
    private let directActors: [SearchActor]
    private let objectURL: String?
    private let postID: String?
    private let actorError: (any Error)?
    private let canSearchActors: Bool

    private(set) var postQueries: [String] = []
    private(set) var postCursors: [String?] = []
    private(set) var actorQueries: [String] = []
    private(set) var objectQueries: [String] = []
    private(set) var postURLQueries: [String] = []

    init(
        posts: [SearchPostMatch] = [],
        directActors: [SearchActor] = [],
        objectURL: String? = nil,
        postID: String? = nil,
        actorError: (any Error)? = nil,
        canSearchActors: Bool = true
    ) {
        self.posts = posts
        self.directActors = directActors
        self.objectURL = objectURL
        self.postID = postID
        self.actorError = actorError
        self.canSearchActors = canSearchActors
    }

    func makeNetwork() -> SearchNetwork {
        SearchNetwork(
            searchPosts: { [unowned self] query, cursor in
                self.postQueries.append(query)
                self.postCursors.append(cursor)
                return SearchPostPage(matches: self.posts, endCursor: "next", hasNextPage: true)
            },
            searchActors: { [unowned self] query in
                self.actorQueries.append(query)
                if let actorError = self.actorError {
                    throw actorError
                }
                return self.directActors
            },
            searchObjectURL: { [unowned self] query in
                self.objectQueries.append(query)
                return self.objectURL
            },
            resolvePostID: { [unowned self] url in
                self.postURLQueries.append(url)
                return self.postID
            },
            canSearchActors: { [unowned self] in self.canSearchActors }
        )
    }
}

private enum SearchServiceFailure: LocalizedError {
    case offline

    var errorDescription: String? {
        "offline"
    }
}

@MainActor
private final class SuspendedGuestSearchNetwork {
    private var postContinuation: CheckedContinuation<[SearchPostMatch], any Error>?
    private var isPostCancellationRequested = false
    private(set) var actorQueries: [String] = []

    func makeNetwork() -> SearchNetwork {
        // Capture strongly: a late search task must never touch a freed fixture.
        SearchNetwork(
            searchPosts: { _, _ in
                try await SearchPostPage(matches: self.loadPosts())
            },
            searchActors: { query in
                self.actorQueries.append(query)
                return []
            },
            searchObjectURL: { _ in nil },
            resolvePostID: { _ in nil },
            canSearchActors: { false }
        )
    }

    func waitForPostRequest(timeout: Duration = .seconds(10)) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while postContinuation == nil {
            guard clock.now < deadline else { return false }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return true
    }

    func cancelPosts() {
        isPostCancellationRequested = true
        postContinuation?.resume(throwing: CancellationError())
        postContinuation = nil
    }

    func completePosts() {
        postContinuation?.resume(returning: [])
        postContinuation = nil
    }

    private func loadPosts() async throws -> [SearchPostMatch] {
        if isPostCancellationRequested {
            throw CancellationError()
        }
        return try await withCheckedThrowingContinuation { continuation in
            if isPostCancellationRequested {
                continuation.resume(throwing: CancellationError())
            } else {
                postContinuation = continuation
            }
        }
    }
}
