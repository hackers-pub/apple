import Apollo
import Foundation
import Observation

enum ActorFollowListKind: String, Identifiable {
    case followers
    case following

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .followers: NSLocalizedString("profile.followers.title", comment: "People who follow the profile's owner")
        case .following: NSLocalizedString("profile.following.title", comment: "People whom the profile's owner follows")
        }
    }

    var emptyTitle: String {
        switch self {
        case .followers: NSLocalizedString("profile.followers.empty", comment: "Nobody follows the profile's owner")
        case .following: NSLocalizedString("profile.following.empty", comment: "The profile's owner follows nobody")
        }
    }

    /// The localized "12 followers" or "12 following".
    func countLabel(_ count: Int) -> String {
        switch self {
        case .followers: L10nPlural.string("profile.followers.count", count)
        case .following: L10nPlural.string("profile.following.count", count)
        }
    }
}

struct ActorFollowRow {
    let actor: HackersPub.ActorFields
    let relationship: HackersPub.RelationshipFields
    /// The other person has not accepted the request yet.
    let isRequested: Bool
}

/// The followers of an actor, or the people the actor follows.
@MainActor
@Observable
final class ActorFollowListModel {
    let kind: ActorFollowListKind
    @ObservationIgnored private let actorID: String
    /// The server lists requests that await approval with the people an actor
    /// follows, but leaves them out of the count. Your own are shown with a label.
    /// On another profile they would claim a relationship that does not exist.
    @ObservationIgnored private let showsRequests: Bool
    @ObservationIgnored private let client: ApolloClient
    @ObservationIgnored private let relationships: ActorRelationshipCoordinator
    @ObservationIgnored private(set) lazy var people = PagedRows<ActorFollowRow>(
        context: .profile,
        // Followers are ranked, so an old tail cannot follow a new first page.
        mergesRefresh: false,
        id: \.actor.id
    ) { [weak self] cursor in
        guard let self else { throw CancellationError() }
        return try await fetch(after: cursor)
    }

    init(
        kind: ActorFollowListKind,
        actorID: String,
        isViewer: Bool,
        client: ApolloClient = apolloClient,
        relationships: ActorRelationshipCoordinator = .shared
    ) {
        self.kind = kind
        self.actorID = actorID
        showsRequests = kind == .following && isViewer
        self.client = client
        self.relationships = relationships
    }

    var visiblePeople: [ActorFollowRow] {
        let blocked = relationships.blockedActorIDs
        return people.rows.filter { !blocked.contains($0.actor.id) }
    }

    private func fetch(after cursor: String?) async throws -> RowsPage<ActorFollowRow> {
        let generation = relationships.beginFetch()
        let page = switch kind {
        case .followers: try await followers(after: cursor)
        case .following: try await following(after: cursor)
        }
        for row in page.rows {
            relationships.seed(ActorRelationshipSnapshot(row.relationship), generation: generation)
        }
        return page
    }

    private func followers(after cursor: String?) async throws -> RowsPage<ActorFollowRow> {
        let query = HackersPub.ActorFollowersQuery(
            id: actorID,
            first: 30,
            after: cursor.map { .some($0) } ?? nil
        )
        guard let actor = try await client.data(of: query, cachePolicy: .networkOnly).node?.asActor else {
            throw ServiceResponseError.notFound
        }
        return page(
            actor.followers.edges.map { edge in
                ActorFollowRow(
                    actor: edge.node.fragments.actorFields,
                    relationship: edge.node.fragments.relationshipFields,
                    isRequested: edge.accepted == nil
                )
            },
            endCursor: actor.followers.pageInfo.endCursor,
            hasNextPage: actor.followers.pageInfo.hasNextPage
        )
    }

    private func following(after cursor: String?) async throws -> RowsPage<ActorFollowRow> {
        let query = HackersPub.ActorFolloweesQuery(
            id: actorID,
            first: 30,
            after: cursor.map { .some($0) } ?? nil
        )
        guard let actor = try await client.data(of: query, cachePolicy: .networkOnly).node?.asActor else {
            throw ServiceResponseError.notFound
        }
        return page(
            actor.followees.edges.map { edge in
                ActorFollowRow(
                    actor: edge.node.fragments.actorFields,
                    relationship: edge.node.fragments.relationshipFields,
                    isRequested: edge.accepted == nil
                )
            },
            endCursor: actor.followees.pageInfo.endCursor,
            hasNextPage: actor.followees.pageInfo.hasNextPage
        )
    }

    private func page(
        _ rows: [ActorFollowRow],
        endCursor: String?,
        hasNextPage: Bool
    ) -> RowsPage<ActorFollowRow> {
        RowsPage(
            rows: rows.filter { showsRequests || !$0.isRequested },
            endCursor: endCursor,
            hasNextPage: hasNextPage
        )
    }
}
