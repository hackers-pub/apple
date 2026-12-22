import Apollo
import Foundation
@testable import HackersPub
import Testing

@Suite("Live relationship service")
struct ActorRelationshipServiceTests {
    private static let operations: [(action: RelationshipAction, operation: String, field: String, payload: String, key: String)] = [
        (.follow, "FollowActorMutation", "followActor", "FollowActorPayload", "followee"),
        (.unfollow, "UnfollowActorMutation", "unfollowActor", "UnfollowActorPayload", "followee"),
        (.cancelRequest, "UnfollowActorMutation", "unfollowActor", "UnfollowActorPayload", "followee"),
        (.block, "BlockActorMutation", "blockActor", "BlockActorPayload", "blockee"),
        (.unblock, "UnblockActorMutation", "unblockActor", "UnblockActorPayload", "blockee"),
        (.removeFollower, "RemoveFollowerMutation", "removeFollower", "RemoveFollowerPayload", "follower")
    ]

    @Test("Each action sends its mutation and returns what the server reports", arguments: operations.indices)
    func success(index: Int) async throws {
        let (action, operation, field, payload, key) = Self.operations[index]
        let actor = """
        {"__typename": "Actor", "id": "bob", "viewerFollowState": "PENDING", "viewerFollows": false,
         "followsViewer": true, "viewerBlocks": false}
        """
        // The payload also names the viewer's side of the relationship.
        let viewer = ["follower", "followee", "blocker"].filter { $0 != key }
            .map { #""\#($0)": {"__typename": "Actor", "id": "viewer"}"# }
            .joined(separator: ", ")
        let transport = StubNetworkTransport([
            operation: [.data(#"{"\#(field)": {"__typename": "\#(payload)", \#(viewer), "\#(key)": \#(actor)}}"#)]
        ])
        let service = LiveActorRelationshipService(client: transport.makeClient())

        let snapshot = try await service.perform(action, actorID: "bob")
        #expect(snapshot == ActorRelationshipSnapshot(
            actorID: "bob",
            followState: .pending,
            followsViewer: true,
            viewerBlocks: false
        ))
        #expect(transport.requests.map(\.operation) == [operation])
    }

    @Test("Refusals keep their category", arguments: operations.indices)
    func refusals(index: Int) async {
        let (action, operation, field, _, _) = Self.operations[index]
        let refusals: [(StubNetworkTransport.Answer, UserFacingError.Category)] = [
            (.data(#"{"\#(field)": {"__typename": "NotAuthenticatedError", "notAuthenticated": ""}}"#), .signedOut),
            (.data(#"{"\#(field)": {"__typename": "InvalidInputError", "inputPath": "actorId"}}"#),
             .invalidInput(field: "actorId")),
            (.errors([GraphQLError(["message": "Not authorized to do this"])]), .notAllowed),
            (.failure(URLError(.timedOut)), .timedOut)
        ]
        for (answer, category) in refusals {
            let service = LiveActorRelationshipService(client: StubNetworkTransport([operation: [answer]]).makeClient())
            do {
                _ = try await service.perform(action, actorID: "bob")
                Issue.record("Expected a failure of category \(category)")
            } catch {
                #expect(UserFacingErrorMapper.map(error, context: .relationship).category == category)
            }
        }
    }
}
