@preconcurrency import Apollo
import Foundation

// The profile uses `ActorRelationshipCoordinator`. This older interface remains
// for the previews and the text views, which look a relationship up by handle.

struct ActorRelationshipState: Equatable {
    let actorId: String
    let handle: String
    let isViewer: Bool
    let viewerFollows: Bool
    let followsViewer: Bool
    let viewerBlocks: Bool

    init(
        actorId: String,
        handle: String,
        isViewer: Bool,
        viewerFollows: Bool,
        followsViewer: Bool,
        viewerBlocks: Bool
    ) {
        self.actorId = actorId
        self.handle = handle
        self.isViewer = isViewer
        self.viewerFollows = viewerFollows
        self.followsViewer = followsViewer
        self.viewerBlocks = viewerBlocks
    }

    init(actor: HackersPub.ActorRelationshipQuery.Data.ActorByHandle) {
        self.init(
            actorId: actor.id,
            handle: actor.handle,
            isViewer: actor.isViewer,
            viewerFollows: actor.viewerFollows,
            followsViewer: actor.followsViewer,
            viewerBlocks: actor.viewerBlocks
        )
    }
}

enum ActorRelationshipAction: Equatable, Sendable {
    case follow
    case unfollow
    case block
    case unblock
    case removeFollower

    fileprivate var coordinatedAction: RelationshipAction {
        switch self {
        case .follow: .follow
        case .unfollow: .unfollow
        case .block: .block
        case .unblock: .unblock
        case .removeFollower: .removeFollower
        }
    }
}

enum ActorRelationshipFetchOutcome: Equatable {
    case found
    case notFound
    case queryFailed
}

enum ActorRelationshipFetchPolicy {
    static func outcome(graphQLErrorsPresent: Bool, actorPresent: Bool) -> ActorRelationshipFetchOutcome {
        if actorPresent {
            return .found
        }
        return graphQLErrorsPresent ? .queryFailed : .notFound
    }
}

struct ActorRelationshipRequestToken: Equatable {
    let handle: String
    fileprivate let generation: Int
}

final class ActorRelationshipStateUpdateGate {
    private var generation = 0

    func begin(handle: String) -> ActorRelationshipRequestToken {
        generation += 1
        return ActorRelationshipRequestToken(handle: handle, generation: generation)
    }

    func invalidate() {
        generation += 1
    }

    func allows(_ request: ActorRelationshipRequestToken, currentHandle: String?) -> Bool {
        request.generation == generation && request.handle == currentHandle
    }
}

enum ActorRelationshipServiceError: LocalizedError {
    case actorNotFound
    case queryFailed
    case invalidInput(String)
    case notAuthenticated
    case operationFailed

    var errorDescription: String? {
        switch self {
        case .actorNotFound:
            NSLocalizedString("actorRelation.error.actorNotFound", comment: "Actor not found")
        case .queryFailed:
            NSLocalizedString("actorRelation.error.queryFailed", comment: "Actor relationship query failed")
        case let .invalidInput(path):
            String(
                format: NSLocalizedString("actorRelation.error.invalidInput", comment: "Invalid actor relation input"),
                path
            )
        case .notAuthenticated:
            NSLocalizedString("actorRelation.error.notAuthenticated", comment: "Not authenticated")
        case .operationFailed:
            NSLocalizedString("actorRelation.error.operationFailed", comment: "Actor relation action failed")
        }
    }
}

enum ActorRelationshipService {
    static func fetch(
        handle: String,
        cachePolicy: CachePolicy.Query.SingleResponse = .networkFirst
    ) async throws -> ActorRelationshipState? {
        let response = try await apolloClient.fetch(
            query: HackersPub.ActorRelationshipQuery(handle: handle),
            cachePolicy: cachePolicy
        )
        return try resolveFetchResult(
            graphQLErrorsPresent: response.errors?.isEmpty == false,
            relationship: response.data?.actorByHandle.map(ActorRelationshipState.init)
        )
    }

    static func resolveFetchResult(
        graphQLErrorsPresent: Bool,
        relationship: ActorRelationshipState?
    ) throws -> ActorRelationshipState? {
        switch ActorRelationshipFetchPolicy.outcome(
            graphQLErrorsPresent: graphQLErrorsPresent,
            actorPresent: relationship != nil
        ) {
        case .found:
            return relationship
        case .notFound:
            return nil
        case .queryFailed:
            throw ActorRelationshipServiceError.queryFailed
        }
    }

    @MainActor
    static func perform(action: ActorRelationshipAction, actorId: String) async throws {
        _ = try await ActorRelationshipCoordinator.shared
            .perform(action.coordinatedAction, actorID: actorId)
            .get()
    }
}

func actorProfileURL(handle: String) -> URL? {
    let normalized = handle.hasPrefix("@") ? handle : "@\(handle)"
    return AppOrigin.current.webURL(path: normalized)
}
