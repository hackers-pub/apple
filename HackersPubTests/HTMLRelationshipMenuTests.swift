import Foundation
@testable import HackersPub
import Testing
import UIKit

private struct RelationshipStub: ActorRelationshipServicing {
    let result: Result<ActorRelationshipSnapshot, ServiceResponseError>

    func perform(_: RelationshipAction, actorID _: String) async throws -> ActorRelationshipSnapshot {
        try result.get()
    }
}

@MainActor
struct HTMLRelationshipMenuTests {
    private nonisolated static func snapshot(_ state: ViewerFollowState, blocks: Bool = false) -> ActorRelationshipSnapshot {
        ActorRelationshipSnapshot(actorID: "actor", followState: state, followsViewer: false, viewerBlocks: blocks)
    }

    private static func title(_ key: String) -> String {
        NSLocalizedString("sneakpeek.action.\(key)", comment: "")
    }

    private func menu(
        _ snapshot: ActorRelationshipSnapshot,
        isViewer: Bool = false,
        answer: Result<ActorRelationshipSnapshot, ServiceResponseError> = .failure(.notAllowed),
        onFetch: @escaping () -> Void = {}
    ) -> HTMLRelationshipMenu {
        HTMLRelationshipMenu(coordinator: ActorRelationshipCoordinator(service: RelationshipStub(result: answer))) { _ in
            onFetch()
            return HTMLRelationshipMenu.Actor(isViewer: isViewer, relationship: snapshot)
        }
    }

    @Test(arguments: [
        (snapshot(.none), ["follow", "block"]),
        (snapshot(.pending), ["cancelRequest", "block"]),
        (snapshot(.accepted), ["unfollow", "block"]),
        (snapshot(.none, blocks: true), ["unblock"])
    ])
    func actionsMatchTheRelationship(relationship: ActorRelationshipSnapshot, expected: [String]) async {
        let actions = await menu(relationship).actions(handle: "@ann")

        #expect(actions.map(\.title) == expected.map(Self.title))
    }

    @Test
    func theViewerAndUnknownActorsHaveNoActions() async {
        #expect(await menu(Self.snapshot(.none), isViewer: true).actions(handle: "@me").isEmpty)
        let failing = HTMLRelationshipMenu(
            coordinator: ActorRelationshipCoordinator(service: RelationshipStub(result: .failure(.notFound)))
        ) { _ in throw ServiceResponseError.notFound }
        #expect(await failing.actions(handle: "@ann").isEmpty)
    }

    @Test
    func aFollowThatNeedsApprovalIsShownAsPendingWithoutAnotherFetch() async {
        var fetches = 0
        let menu = menu(Self.snapshot(.none), answer: .success(Self.snapshot(.pending))) { fetches += 1 }
        _ = await menu.actions(handle: "@ann")

        await menu.perform(.follow, actorID: "actor")

        #expect(await menu.actions(handle: "@ann").map(\.title) == [Self.title("cancelRequest"), Self.title("block")])
        #expect(fetches == 1)
    }

    @Test
    func aRefusalIsReportedAndChangesNothing() async {
        let menu = menu(Self.snapshot(.accepted))
        var errors: [UserFacingError] = []
        menu.onError = { errors.append($0) }
        _ = await menu.actions(handle: "@ann")

        await menu.perform(.unfollow, actorID: "actor")

        #expect(errors == [UserFacingError(category: .notAllowed, context: .relationship)])
        #expect(await menu.actions(handle: "@ann").first?.title == Self.title("unfollow"))
    }
}
