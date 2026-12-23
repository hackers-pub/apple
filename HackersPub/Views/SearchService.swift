import Apollo
import Foundation

#if DEBUG
    enum UITestLaunchConfiguration {
        private static let searchStubArgument = "-com.hackerspub.ui-test.search-stub"
        private static let seedRecentSearchArgument = "-com.hackerspub.ui-test.seed-recent-search"
        private static let resetSearchStateArgument = "-com.hackerspub.ui-test.reset-search-state"
        private static let forceGuestArgument = "-com.hackerspub.ui-test.force-guest"
        private static let noLiveRootNetworkArgument = "-com.hackerspub.ui-test.no-live-root-network"
        private static let seedRouterSearchArgument = "-com.hackerspub.ui-test.seed-router-search"

        private static var arguments: [String] {
            ProcessInfo.processInfo.arguments
        }

        static var usesSearchStub: Bool {
            usesSearchStub(arguments: arguments)
        }

        static func usesSearchStub(arguments: [String]) -> Bool {
            arguments.contains(searchStubArgument)
        }

        static var seedsRecentSearch: Bool {
            arguments.contains(seedRecentSearchArgument)
        }

        static var resetsSearchState: Bool {
            arguments.contains(resetSearchStateArgument)
        }

        static var forcesGuestSession: Bool {
            arguments.contains(forceGuestArgument)
        }

        static var disablesRootTimelineNetwork: Bool {
            disablesRootTimelineNetwork(arguments: arguments)
        }

        static func disablesRootTimelineNetwork(arguments: [String]) -> Bool {
            arguments.contains(noLiveRootNetworkArgument)
        }

        static var seedsRouterSearch: Bool {
            arguments.contains(seedRouterSearchArgument)
        }

        static let seededRouterSearchQuery = "ui test router search"
    }
#endif

struct SearchActor: Identifiable, Hashable {
    let id: String
    /// Plain text; `nil` when there is only the handle.
    let name: String?
    /// The custom emoji in the name.
    let nameEmoji: [String: URL]
    let handle: String
    let avatarURL: String

    init(id: String, name: String?, nameEmoji: [String: URL] = [:], handle: String, avatarURL: String) {
        self.id = id
        self.name = name
        self.nameEmoji = nameEmoji
        self.handle = handle
        self.avatarURL = avatarURL
    }

    private init(id: String, name: String?, rawName: String?, handle: String, avatarURL: String) {
        let plainName = ActorNameFormatter.plain(name: name, rawName: rawName, handle: handle)
        self.init(
            id: id,
            name: plainName == handle ? nil : plainName,
            nameEmoji: HTMLCustomEmoji.sources(in: name),
            handle: handle,
            avatarURL: avatarURL
        )
    }

    init(_ actor: HackersPub.PostFields.Actor) {
        self.init(id: actor.id, name: actor.name, rawName: actor.rawName, handle: actor.handle, avatarURL: actor.avatarUrl)
    }

    init(_ actor: HackersPub.SearchActorsByHandleQuery.Data.SearchActorsByHandle) {
        self.init(id: actor.id, name: actor.name, rawName: actor.rawName, handle: actor.handle, avatarURL: actor.avatarUrl)
    }
}

struct SearchPostMatch {
    let result: SearchResultType
    let actor: SearchActor
    let postID: String

    init(result: SearchResultType, actor: SearchActor, postID: String? = nil) {
        self.result = result
        self.actor = actor
        guard let postID = postID ?? result.postID else {
            preconditionFailure("Search post matches must have a post identity")
        }
        self.postID = postID
    }

    init(post: HackersPub.PostFields) {
        self.init(result: .post(post), actor: SearchActor(post.actor), postID: post.id)
    }
}

struct SearchPostPage {
    let matches: [SearchPostMatch]
    var endCursor: String?
    var hasNextPage = false
}

struct SearchNetwork {
    let searchPosts: @MainActor (_ query: String, _ cursor: String?) async throws -> SearchPostPage
    let searchActors: @MainActor (String) async throws -> [SearchActor]
    let searchObjectURL: @MainActor (String) async throws -> String?
    let resolvePostID: @MainActor (String) async throws -> String?
    let canSearchActors: @MainActor () -> Bool

    init(
        searchPosts: @escaping @MainActor (_ query: String, _ cursor: String?) async throws -> SearchPostPage,
        searchActors: @escaping @MainActor (String) async throws -> [SearchActor],
        searchObjectURL: @escaping @MainActor (String) async throws -> String?,
        resolvePostID: @escaping @MainActor (String) async throws -> String?,
        canSearchActors: @escaping @MainActor () -> Bool = { true }
    ) {
        self.searchPosts = searchPosts
        self.searchActors = searchActors
        self.searchObjectURL = searchObjectURL
        self.resolvePostID = resolvePostID
        self.canSearchActors = canSearchActors
    }

    /// The network answers first. Repeating a search must find what is new, and
    /// the cache is only for being offline.
    @MainActor
    static func live(
        client: ApolloClient = apolloClient,
        visibility: PostRowVisibility = PostRowVisibility()
    ) -> SearchNetwork {
        SearchNetwork(
            searchPosts: { query, cursor in
                let generation = visibility.interactions.beginFetch()
                let response = try await client.response(
                    of: HackersPub.SearchPostQuery(
                        query: query,
                        first: 20,
                        after: cursor.map { .some($0) } ?? nil
                    ),
                    cachePolicy: .networkFirst
                )
                let connection = response.data.searchPost
                let posts = connection.edges.map(\.node.fragments.postFields)
                // Offline, the cache answers with what was known before.
                if !response.isCached {
                    visibility.seed(posts, generation: generation)
                }
                return SearchPostPage(
                    matches: posts.map(SearchPostMatch.init(post:)),
                    endCursor: connection.pageInfo.endCursor,
                    hasNextPage: connection.pageInfo.hasNextPage
                )
            },
            searchActors: { prefix in
                try await client.data(
                    of: HackersPub.SearchActorsByHandleQuery(prefix: prefix),
                    cachePolicy: .networkFirst
                ).searchActorsByHandle.map(SearchActor.init)
            },
            searchObjectURL: { query in
                try await client.data(
                    of: HackersPub.SearchObjectQuery(query: query),
                    cachePolicy: .networkFirst
                ).searchObject?.asSearchedObject?.url
            },
            resolvePostID: { url in
                try await client.data(
                    of: HackersPub.PostByUrlQuery(url: url),
                    cachePolicy: .networkFirst
                ).postByUrl?.id
            },
            canSearchActors: { AuthManager.shared.isAuthenticated }
        )
    }

    #if DEBUG
        @MainActor
        static func configured(arguments: [String], live: SearchNetwork) -> SearchNetwork {
            guard UITestLaunchConfiguration.usesSearchStub(arguments: arguments) else {
                return live
            }
            return uiTestStub
        }

        @MainActor
        private static let uiTestStub = SearchNetwork(
            searchPosts: { _, _ in
                SearchPostPage(matches: [
                    SearchPostMatch(
                        result: .resolvedPost(id: "ui-test-post", url: "https://example.com/ui-test-post"),
                        actor: SearchActor(
                            id: "ui-test-actor",
                            name: "UI test actor",
                            handle: "@ui-test@example.com",
                            avatarURL: "https://example.com/avatar.png"
                        )
                    )
                ])
            },
            searchActors: { _ in [] },
            searchObjectURL: { _ in nil },
            resolvePostID: { _ in nil },
            canSearchActors: { false }
        )
    #endif
}

@MainActor
struct SearchService {
    private let network: SearchNetwork

    init() {
        #if DEBUG
            network = SearchNetwork.configured(
                arguments: ProcessInfo.processInfo.arguments,
                live: .live()
            )
        #else
            network = .live()
        #endif
    }

    init(network: SearchNetwork) {
        self.network = network
    }

    func morePosts(query: String, after cursor: String) async throws -> SearchPostPage {
        try await network.searchPosts(query, cursor)
    }

    func search(query: String) async throws -> SearchResults {
        async let postsTask = capture { try await network.searchPosts(query, nil) }
        async let objectTask = capture { try await network.searchObjectURL(query) }

        let actorOutcome: Result<[SearchActor], Error>
        if network.canSearchActors() {
            actorOutcome = try await capture { try await network.searchActors(query) }
        } else {
            actorOutcome = .success([])
        }

        let (postOutcome, objectOutcome) = try await(postsTask, objectTask)
        try Task.checkCancellation()

        var results = SearchResults()
        var seenActorIDs = Set<String>()
        var seenPostIdentities = Set<String>()

        switch actorOutcome {
        case let .success(actors):
            appendDirectActors(actors, to: &results, seenActorIDs: &seenActorIDs)
        case let .failure(error):
            results.sectionFailures[.accounts] = message(for: error)
        }

        switch postOutcome {
        case let .success(page):
            results.posts = page.matches.map(\.result)
            results.nextPostsCursor = page.hasNextPage ? page.endCursor : nil
            seenPostIdentities.formUnion(page.matches.map(\.postID))
            appendRelatedActors(from: page.matches, to: &results, seenActorIDs: &seenActorIDs)
        case let .failure(error):
            results.sectionFailures[.posts] = message(for: error)
        }

        switch objectOutcome {
        case let .success(objectURL):
            if let objectURL {
                try await appendResolvedObject(
                    from: objectURL,
                    to: &results,
                    seenActorIDs: &seenActorIDs,
                    seenPostIdentities: &seenPostIdentities
                )
            }
        case let .failure(error):
            results.errorMessage = message(for: error)
        }

        return results
    }

    private func message(for error: any Error) -> String {
        UserFacingErrorMapper.map(error, context: .search).localizedDescription
    }

    private func appendDirectActors(
        _ actors: [SearchActor],
        to results: inout SearchResults,
        seenActorIDs: inout Set<String>
    ) {
        for actor in actors where seenActorIDs.insert(actor.id).inserted {
            results.directActors.append(.actor(actor))
        }
    }

    private func appendRelatedActors(
        from postMatches: [SearchPostMatch],
        to results: inout SearchResults,
        seenActorIDs: inout Set<String>
    ) {
        for match in postMatches where seenActorIDs.insert(match.actor.id).inserted {
            results.relatedActors.append(.actor(match.actor))
        }
    }

    private func appendResolvedObject(
        from objectURL: String,
        to results: inout SearchResults,
        seenActorIDs: inout Set<String>,
        seenPostIdentities: inout Set<String>
    ) async throws {
        guard let resolvedURL = URL(string: objectURL) else { return }

        if case let .profile(handle) = HackersPubURLRouter.resolve(resolvedURL) {
            guard network.canSearchActors() else { return }
            let actorOutcome = try await capture { try await network.searchActors(handle) }
            switch actorOutcome {
            case let .success(actors):
                appendDirectActors(actors, to: &results, seenActorIDs: &seenActorIDs)
            case let .failure(error):
                results.sectionFailures[.accounts] = message(for: error)
            }
            return
        }

        let postOutcome = try await capture { try await network.resolvePostID(objectURL) }
        switch postOutcome {
        case let .success(postID):
            guard let postID else { return }
            guard seenPostIdentities.insert(postID).inserted else { return }
            results.posts.append(.resolvedPost(id: postID, url: objectURL))
        case let .failure(error):
            results.errorMessage = message(for: error)
        }
    }

    private func capture<Value>(
        _ request: () async throws -> Value
    ) async throws -> Result<Value, Error> {
        do {
            let value = try await request()
            try Task.checkCancellation()
            return .success(value)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return .failure(error)
        }
    }
}
