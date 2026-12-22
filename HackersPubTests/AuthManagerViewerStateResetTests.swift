import Apollo
import ApolloAPI
import Foundation
@testable import HackersPub
import Testing

/// What one account shared, saved or followed must not show up for the next one.
@MainActor
struct AuthManagerViewerStateResetTests {
    private let credentials = TestSessionCredentialStore(values: ["sessionToken": "first-token"])
    private let actorID = "actor-\(UUID().uuidString)"
    private let postID = "post-\(UUID().uuidString)"

    @Test func signingOutForgetsTheViewer() async {
        let manager = await signedInManager()
        fillStores()

        await manager.signOut()

        #expect(manager.sessionToken == nil)
        expectEmptyStores()
    }

    @Test func aForcedInvalidationForgetsTheViewer() async {
        let manager = await signedInManager()
        fillStores()

        await manager.invalidateLocalSession()

        #expect(manager.sessionToken == nil)
        expectEmptyStores()
    }

    @Test func signingInAsSomeoneElseForgetsTheViewer() async throws {
        let manager = await signedInManager()
        fillStores()

        try await manager.persistAndInstallSession("second-token")

        #expect(manager.sessionToken == "second-token")
        expectEmptyStores()
    }

    private func signedInManager() async -> AuthManager {
        await credentials.allowDeletes()
        let manager = AuthManager(
            client: ApolloClient(
                networkTransport: OfflineNetworkTransport(),
                store: ApolloStore(cache: InMemoryNormalizedCache())
            ),
            sessionCredentialStore: credentials,
            sessionInvalidationStore: TestSessionInvalidationStore(),
            resetViewerState: AuthManager.resetSharedViewerState
        )
        await manager.loadSession()
        #expect(manager.sessionToken == "first-token")
        return manager
    }

    private func fillStores() {
        _ = PostInteractionStore.shared.entry(for: PostInteractionSeed(
            postID: postID,
            actorID: actorID,
            viewerHasShared: true,
            viewerHasBookmarked: true,
            shares: 1,
            quotes: 0,
            replies: 0,
            reactions: 0
        ))
        _ = ActorRelationshipCoordinator.shared.entry(for: ActorRelationshipSnapshot(
            actorID: actorID,
            followState: .accepted,
            followsViewer: false,
            viewerBlocks: false
        ))
        #expect(PostInteractionStore.shared.entry(forID: postID) != nil)
        #expect(ActorRelationshipCoordinator.shared.snapshot(for: actorID) != nil)
    }

    private func expectEmptyStores(sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(PostInteractionStore.shared.entry(forID: postID) == nil, sourceLocation: sourceLocation)
        #expect(ActorRelationshipCoordinator.shared.snapshot(for: actorID) == nil, sourceLocation: sourceLocation)
    }
}
