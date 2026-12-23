@preconcurrency import Apollo
import Foundation
import Observation

struct BlockedAccount: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    var nameEmoji: [String: URL] = [:]
    let handle: String
    let avatarURL: String
    let relationship: ActorRelationshipSnapshot
}

/// The accounts that the viewer blocks, newest first. An account leaves the list when any screen
/// unblocks it.
@MainActor
@Observable
final class BlockedAccountsModel {
    typealias Fetch = @MainActor (_ cursor: String?) async throws -> RowsPage<BlockedAccount>

    private static let pageSize: Int32 = 20

    let pages: PagedRows<BlockedAccount>
    var failure: UserFacingError?
    @ObservationIgnored private let relationships: ActorRelationshipCoordinator

    init(client: ApolloClient = apolloClient, relationships: ActorRelationshipCoordinator = .shared) {
        self.relationships = relationships
        pages = PagedRows(context: .settings, mergesRefresh: false, id: \.id) { cursor in
            let generation = relationships.beginFetch()
            let query = HackersPub.BlockedActorsQuery(
                first: .some(Self.pageSize),
                after: cursor.map(GraphQLNullable.some) ?? .none
            )
            guard let viewer = try await client.data(of: query, cachePolicy: .networkOnly).viewer else {
                throw ServiceResponseError.notAuthenticated
            }
            let connection = viewer.actor.blockedActors
            let accounts = connection.edges.map { BlockedAccount($0.node) }
            return RowsPage(
                rows: accounts,
                endCursor: connection.pageInfo.endCursor,
                hasNextPage: connection.pageInfo.hasNextPage
            ) {
                for account in accounts {
                    relationships.seed(account.relationship, generation: generation)
                }
            }
        }
    }

    var accounts: [BlockedAccount] {
        pages.rows.filter { relationship(of: $0).snapshot.viewerBlocks }
    }

    func relationship(of account: BlockedAccount) -> ActorRelationshipEntry {
        relationships.entry(for: account.relationship)
    }

    func unblock(_ account: BlockedAccount) async {
        if case let .failure(error) = await relationships.perform(.unblock, actorID: account.id) {
            failure = error
        }
    }
}

private extension BlockedAccount {
    init(_ node: HackersPub.BlockedActorsQuery.Data.Viewer.Actor.BlockedActors.Edge.Node) {
        let actor = node.fragments.actorFields
        self.init(
            id: actor.id,
            name: ActorNameFormatter.plain(name: actor.name, rawName: actor.rawName, handle: actor.handle),
            nameEmoji: HTMLCustomEmoji.sources(in: actor.name),
            handle: actor.handle,
            avatarURL: actor.avatarUrl,
            relationship: ActorRelationshipSnapshot(node.fragments.relationshipFields)
        )
    }
}
