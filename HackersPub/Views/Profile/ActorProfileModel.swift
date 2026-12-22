import Apollo
import Foundation
import Observation

typealias ProfileActor = HackersPub.ActorByHandleQuery.Data.ActorByHandle

/// One actor's profile: the header, the relationship and three lists of posts.
@MainActor
@Observable
final class ActorProfileModel {
    struct RelationshipFailure: Equatable {
        let action: RelationshipAction
        let error: UserFacingError
    }

    private(set) var actor: ProfileActor
    var relationshipFailure: RelationshipFailure?
    var isConfirmingBlock = false
    @ObservationIgnored let visibility: PostRowVisibility
    @ObservationIgnored private let client: ApolloClient
    /// The first page of posts that came with the profile. Used once.
    @ObservationIgnored private var firstPage: RowsPage<HackersPub.PostFields>?

    @ObservationIgnored private(set) lazy var posts = makeRows(initialRows: firstPage?.rows ?? []) { model, cursor in
        try await model.fetchPosts(after: cursor)
    }
    @ObservationIgnored private(set) lazy var notes = makeRows { model, cursor in
        try await model.fetchNotes(after: cursor)
    }
    @ObservationIgnored private(set) lazy var articles = makeRows { model, cursor in
        try await model.fetchArticles(after: cursor)
    }

    /// The caller has already given the profile's posts and relationship to the
    /// shared stores.
    init(
        actor: ProfileActor,
        client: ApolloClient = apolloClient,
        visibility: PostRowVisibility = PostRowVisibility()
    ) {
        self.actor = actor
        self.client = client
        self.visibility = visibility
        firstPage = Self.postsPage(of: actor)
    }

    /// The relationship as every screen shows it.
    var relationship: ActorRelationshipEntry {
        visibility.relationships.entry(for: ActorRelationshipSnapshot(actor.fragments.relationshipFields))
    }

    var followCounts: ActorFollowCounts {
        ActorFollowCounts(
            followers: actor.followers.totalCount,
            following: actor.followees.totalCount,
            loaded: ActorRelationshipSnapshot(actor.fragments.relationshipFields),
            current: relationship.snapshot
        )
    }

    func rows(for tab: ActorProfileTab) -> PagedRows<HackersPub.PostFields> {
        switch tab {
        case .posts: posts
        case .notes: notes
        case .articles: articles
        }
    }

    func visiblePosts(for tab: ActorProfileTab) -> [HackersPub.PostFields] {
        rows(for: tab).rows.filter { post in
            !visibility.isHidden(PostRowSubject(post: post), onProfileOf: actor.id)
        }
    }

    /// The posts request also brings the header and the relationship.
    func refresh(_ tab: ActorProfileTab) async {
        await posts.refresh()
        if tab != .posts {
            await rows(for: tab).refresh()
        }
    }

    /// What a button does: a block asks first, everything else starts at once.
    func request(_ action: RelationshipAction) {
        if action == .block {
            isConfirmingBlock = true
        } else {
            start(action)
        }
    }

    /// Starts before it returns, so that the action belongs to the account that
    /// is signed in at the tap.
    func start(_ action: RelationshipAction) {
        Task.immediate {
            await perform(action)
        }
    }

    private func perform(_ action: RelationshipAction) async {
        relationshipFailure = nil
        let result = await visibility.relationships.perform(action, actorID: actor.id)
        if case let .failure(error) = result {
            relationshipFailure = RelationshipFailure(action: action, error: error)
        }
    }

    private func makeRows(
        initialRows: [HackersPub.PostFields] = [],
        fetch: @escaping @MainActor (ActorProfileModel, String?) async throws -> RowsPage<HackersPub.PostFields>
    ) -> PagedRows<HackersPub.PostFields> {
        PagedRows(context: .profile, initialRows: initialRows, mergesRefresh: true, id: \.id) { [weak self] cursor in
            guard let self else { throw CancellationError() }
            return try await fetch(self, cursor)
        }
    }

    private func fetchPosts(after cursor: String?) async throws -> RowsPage<HackersPub.PostFields> {
        if cursor == nil, let page = firstPage {
            firstPage = nil
            return page
        }
        let postGeneration = visibility.interactions.beginFetch()
        let relationshipGeneration = visibility.relationships.beginFetch()
        let query = HackersPub.ActorByHandleQuery(
            handle: actor.handle,
            after: cursor.map { .some($0) } ?? nil,
            before: nil,
            first: 20,
            last: nil
        )
        let found = try await client.data(of: query, cachePolicy: .networkOnly).actorByHandle
        let actor = try validated(found) { $0.id }
        visibility.relationships.seed(
            ActorRelationshipSnapshot(actor.fragments.relationshipFields),
            generation: relationshipGeneration
        )
        var page = Self.postsPage(of: actor)
        visibility.seed(page.rows, generation: postGeneration)
        page.accept = { [weak self] in self?.actor = actor }
        return page
    }

    private func fetchNotes(after cursor: String?) async throws -> RowsPage<HackersPub.PostFields> {
        let generation = visibility.interactions.beginFetch()
        let query = HackersPub.ActorNotesQuery(
            handle: actor.handle,
            after: cursor.map { .some($0) } ?? nil,
            before: nil,
            first: 20,
            last: nil
        )
        let found = try await client.data(of: query, cachePolicy: .networkOnly).actorByHandle
        let actor = try validated(found) { $0.id }
        let posts = actor.notes.edges.map(\.node.fragments.postFields)
        visibility.seed(posts, generation: generation)
        return RowsPage(
            rows: posts,
            endCursor: actor.notes.pageInfo.endCursor,
            hasNextPage: actor.notes.pageInfo.hasNextPage
        )
    }

    private func fetchArticles(after cursor: String?) async throws -> RowsPage<HackersPub.PostFields> {
        let generation = visibility.interactions.beginFetch()
        let query = HackersPub.ActorArticlesQuery(
            handle: actor.handle,
            after: cursor.map { .some($0) } ?? nil,
            before: nil,
            first: 20,
            last: nil
        )
        let found = try await client.data(of: query, cachePolicy: .networkOnly).actorByHandle
        let actor = try validated(found) { $0.id }
        let posts = actor.articles.edges.map(\.node.fragments.postFields)
        visibility.seed(posts, generation: generation)
        return RowsPage(
            rows: posts,
            endCursor: actor.articles.pageInfo.endCursor,
            hasNextPage: actor.articles.pageInfo.hasNextPage
        )
    }

    /// A handle can come to mean another actor, whose posts do not belong here.
    private func validated<Found>(_ found: Found?, id: (Found) -> String) throws -> Found {
        guard let found, id(found) == actor.id else {
            throw ServiceResponseError.notFound
        }
        return found
    }

    private static func postsPage(of actor: ProfileActor) -> RowsPage<HackersPub.PostFields> {
        RowsPage(
            rows: actor.posts.edges.map(\.node.fragments.postFields),
            endCursor: actor.posts.pageInfo.endCursor,
            hasNextPage: actor.posts.pageInfo.hasNextPage
        )
    }
}
