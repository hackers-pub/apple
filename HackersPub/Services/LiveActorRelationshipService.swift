import Apollo
import Foundation

extension ActorRelationshipCoordinator {
    /// Shared by all windows.
    static let shared = ActorRelationshipCoordinator(service: LiveActorRelationshipService())
}

struct LiveActorRelationshipService: ActorRelationshipServicing {
    private let client: ApolloClient

    init(client: ApolloClient = apolloClient) {
        self.client = client
    }

    func perform(_ action: RelationshipAction, actorID: String) async throws -> ActorRelationshipSnapshot {
        let relationship: HackersPub.RelationshipFields
        switch action {
        case .follow:
            let result = try await client.payload(of: HackersPub.FollowActorMutation(actorId: actorID)).followActor
            guard let actor = result.asFollowActorPayload?.followee else {
                throw ServiceResponseError(
                    invalidInputPath: result.asInvalidInputError?.inputPath,
                    isNotAuthenticated: result.asNotAuthenticatedError != nil,
                    isNotAllowed: result.asActorSuspendedError != nil || result.asOrganizationPermissionError != nil
                )
            }
            relationship = actor.fragments.relationshipFields
        case .cancelRequest, .unfollow:
            let mutation = HackersPub.UnfollowActorMutation(actorId: actorID)
            let result = try await client.payload(of: mutation).unfollowActor
            guard let actor = result.asUnfollowActorPayload?.followee else {
                throw ServiceResponseError(
                    invalidInputPath: result.asInvalidInputError?.inputPath,
                    isNotAuthenticated: result.asNotAuthenticatedError != nil
                )
            }
            relationship = actor.fragments.relationshipFields
        case .block:
            let result = try await client.payload(of: HackersPub.BlockActorMutation(actorId: actorID)).blockActor
            guard let actor = result.asBlockActorPayload?.blockee else {
                throw ServiceResponseError(
                    invalidInputPath: result.asInvalidInputError?.inputPath,
                    isNotAuthenticated: result.asNotAuthenticatedError != nil
                )
            }
            relationship = actor.fragments.relationshipFields
        case .unblock:
            let mutation = HackersPub.UnblockActorMutation(actorId: actorID)
            let result = try await client.payload(of: mutation).unblockActor
            guard let actor = result.asUnblockActorPayload?.blockee else {
                throw ServiceResponseError(
                    invalidInputPath: result.asInvalidInputError?.inputPath,
                    isNotAuthenticated: result.asNotAuthenticatedError != nil
                )
            }
            relationship = actor.fragments.relationshipFields
        case .removeFollower:
            let mutation = HackersPub.RemoveFollowerMutation(actorId: actorID)
            let result = try await client.payload(of: mutation).removeFollower
            guard let actor = result.asRemoveFollowerPayload?.follower else {
                throw ServiceResponseError(
                    invalidInputPath: result.asInvalidInputError?.inputPath,
                    isNotAuthenticated: result.asNotAuthenticatedError != nil
                )
            }
            relationship = actor.fragments.relationshipFields
        }
        return ActorRelationshipSnapshot(relationship)
    }
}

extension ActorRelationshipSnapshot {
    init(_ fields: HackersPub.RelationshipFields) {
        self.init(
            actorID: fields.id,
            followState: ViewerFollowState(fields.viewerFollowState),
            followsViewer: fields.followsViewer,
            viewerBlocks: fields.viewerBlocks
        )
    }
}

private extension ViewerFollowState {
    init(_ value: GraphQLEnum<HackersPub.ViewerFollowState>) {
        self = switch value {
        case .case(.accepted): .accepted
        case .case(.pending): .pending
        case .case(.none), .unknown: .none
        }
    }
}
