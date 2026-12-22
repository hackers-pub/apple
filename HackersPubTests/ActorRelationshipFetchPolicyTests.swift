@testable import HackersPub
import Testing

struct ActorRelationshipFetchPolicyTests {
    @Test func distinguishesUsablePartialDataFromErrorOnlyAndNotFoundResponses() throws {
        #expect(
            ActorRelationshipFetchPolicy.outcome(
                graphQLErrorsPresent: true,
                actorPresent: true
            ) == .found
        )
        #expect(
            ActorRelationshipFetchPolicy.outcome(
                graphQLErrorsPresent: true,
                actorPresent: false
            ) == .queryFailed
        )
        #expect(
            ActorRelationshipFetchPolicy.outcome(
                graphQLErrorsPresent: false,
                actorPresent: false
            ) == .notFound
        )

        let relationship = actorRelationshipState()
        #expect(
            try ActorRelationshipService.resolveFetchResult(
                graphQLErrorsPresent: true,
                relationship: relationship
            ) == relationship
        )
        do {
            _ = try ActorRelationshipService.resolveFetchResult(
                graphQLErrorsPresent: true,
                relationship: nil
            )
            Issue.record("Expected queryFailed relationship response")
        } catch let error as ActorRelationshipServiceError {
            guard case .queryFailed = error else {
                Issue.record("Expected queryFailed relationship response, received \(error)")
                return
            }
        } catch {
            Issue.record("Expected ActorRelationshipServiceError, received \(error)")
        }
        #expect(
            try ActorRelationshipService.resolveFetchResult(
                graphQLErrorsPresent: false,
                relationship: nil
            ) == nil
        )
    }

    @Test func acceptsTheCurrentRelationshipRequestForItsActor() {
        let gate = ActorRelationshipStateUpdateGate()
        let currentRequest = gate.begin(handle: "@alice")

        #expect(gate.allows(currentRequest, currentHandle: "@alice"))
    }

    @Test func rejectsStaleRelationshipRequestsAndRequestsForAnotherActor() {
        let gate = ActorRelationshipStateUpdateGate()
        let staleRequest = gate.begin(handle: "@alice")
        let currentRequest = gate.begin(handle: "@alice")

        #expect(!gate.allows(staleRequest, currentHandle: "@alice"))
        #expect(gate.allows(currentRequest, currentHandle: "@alice"))
        #expect(!gate.allows(currentRequest, currentHandle: "@bob"))
    }

    @Test func invalidatingTheRelationshipGatePreventsLateWrites() {
        let gate = ActorRelationshipStateUpdateGate()
        let pendingRequest = gate.begin(handle: "@alice")

        gate.invalidate()
        #expect(!gate.allows(pendingRequest, currentHandle: "@alice"))
    }
}

private func actorRelationshipState() -> ActorRelationshipState {
    ActorRelationshipState(
        actorId: "actor-id",
        handle: "@alice",
        isViewer: false,
        viewerFollows: false,
        followsViewer: false,
        viewerBlocks: false
    )
}
