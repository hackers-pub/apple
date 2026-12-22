import Apollo
import Foundation
@testable import HackersPub
import Testing

@MainActor
@Suite("Profile actions")
struct ActorProfileActionTests {
    private let service = RecordingRelationshipService()

    private func makeModel(token: @escaping @MainActor () -> String = { "token" }) async throws -> ActorProfileModel {
        let json = """
        {"actorByHandle": {"__typename": "Actor", "id": "bob", "handle": "@bob@example.com", "isViewer": false,
          "name": "Bob", "rawName": "Bob", "bio": null, "avatarUrl": "https://example.com/bob.webp",
          "viewerFollowState": "NONE", "viewerFollows": false, "followsViewer": true, "viewerBlocks": false,
          "url": null, "fields": [], "account": null,
          "followers": {"__typename": "ActorFollowersConnection", "totalCount": 7},
          "followees": {"__typename": "ActorFolloweesConnection", "totalCount": 3},
          "posts": \(PostJSON.connection([]))}}
        """
        let data = try await HackersPub.ActorByHandleQuery.Data(data: PostJSON.object(json))
        return try ActorProfileModel(
            actor: #require(data.actorByHandle),
            client: StubNetworkTransport([:]).makeClient(),
            visibility: PostRowVisibility(
                interactions: PostInteractionStore(),
                relationships: ActorRelationshipCoordinator(
                    service: service,
                    currentBinding: { AuthRequestCredentialBinding(sessionToken: token()) }
                )
            )
        )
    }

    @Test("An action belongs to the account that was signed in at the tap")
    func accountIsTakenAtTheTap() async throws {
        let session = Session()
        let model = try await makeModel { session.token }
        model.start(.follow)
        session.token = "someone else"
        await expectEventually { service.actions == [.follow] }
        let binding = try #require(service.bindings.first ?? nil)
        #expect(throws: Never.self) { try binding.validate("alice") }
        #expect(throws: (any Error).self) { try binding.validate("someone else") }
    }

    @Test("UX-5d: a block asks first, and nothing else does")
    func blockIsConfirmed() async throws {
        let model = try await makeModel()
        model.request(.block)
        #expect(model.isConfirmingBlock)
        await runQueuedMainActorWork()
        #expect(service.actions.isEmpty)

        model.isConfirmingBlock = false
        model.request(.follow)
        #expect(!model.isConfirmingBlock)
        await expectEventually { service.actions == [.follow] }
    }

    @Test("Follower counts follow what the viewer does")
    func followCounts() async throws {
        let model = try await makeModel()
        #expect(model.followCounts.followers == 7)
        #expect(model.followCounts.following == 3)
        model.start(.follow)
        await expectEventually { model.followCounts.followers == 8 }
        // A block ends both directions.
        model.start(.block)
        await expectEventually { model.followCounts.following == 2 }
        #expect(model.followCounts.followers == 7)
    }
}

@MainActor
private final class Session {
    var token = "alice"
}

@MainActor
private final class RecordingRelationshipService: ActorRelationshipServicing {
    private(set) var actions: [RelationshipAction] = []
    private(set) var bindings: [AuthRequestCredentialBinding?] = []

    @MainActor
    func perform(_ action: RelationshipAction, actorID: String) async throws -> ActorRelationshipSnapshot {
        actions.append(action)
        bindings.append(.current)
        return ActorRelationshipSnapshot(
            actorID: actorID,
            followState: action == .follow ? .accepted : .none,
            followsViewer: action != .block,
            viewerBlocks: action == .block
        )
    }
}
