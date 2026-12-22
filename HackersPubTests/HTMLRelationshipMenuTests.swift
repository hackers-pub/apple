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
private final class SignedInAccount {
    var session: AuthSessionIdentity

    init(session: AuthSessionIdentity) {
        self.session = session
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

    @Test
    func blockingAsksFirstAndSaysWhomAndWhat() async throws {
        let coordinator = ActorRelationshipCoordinator(
            service: RelationshipStub(result: .success(Self.snapshot(.none, blocks: true)))
        )
        let menu = HTMLRelationshipMenu(coordinator: coordinator) { _ in
            HTMLRelationshipMenu.Actor(isViewer: false, relationship: Self.snapshot(.accepted))
        }

        let block = try #require(await menu.actions(handle: "@ann@example.com").last as? UIMenu)
        #expect(block.options.contains(.destructive))
        #expect(!block.options.contains(.displayInline), "Opening the menu must not show the action itself")
        let confirm = try #require(block.children.first as? UIAction)
        #expect(block.children.count == 1)
        #expect(confirm.title == String(format: NSLocalizedString("sneakpeek.block.confirm", comment: ""), "@ann@example.com"))
        #expect(confirm.subtitle == NSLocalizedString("profile.block.confirm.message", comment: ""))
        #expect(confirm.attributes.contains(.destructive))

        confirm.performWithSender(nil, target: nil)
        await expectEventually { coordinator.snapshot(for: "actor")?.viewerBlocks == true }
    }

    // MARK: - Account changes

    private static let first = AuthSessionIdentity(token: "first", generation: 1)
    private static let second = AuthSessionIdentity(token: "second", generation: 2)

    /// The answer arrives after another account signed in, whose own data about
    /// the same actor may already be there.
    @Test(arguments: [false, true])
    func anAnswerForThePreviousAccountIsDiscarded(newAccountKnowsActor: Bool) async {
        let coordinator = ActorRelationshipCoordinator(service: RelationshipStub(result: .failure(.notAllowed)))
        let signedIn = SignedInAccount(session: Self.first)
        var switchesAccount = true
        let menu = HTMLRelationshipMenu(coordinator: coordinator, fetch: { _ in
            guard switchesAccount else {
                return HTMLRelationshipMenu.Actor(isViewer: false, relationship: Self.snapshot(.none))
            }
            switchesAccount = false
            signedIn.session = Self.second
            coordinator.reset()
            if newAccountKnowsActor {
                coordinator.seed(Self.snapshot(.pending), generation: coordinator.beginFetch())
            }
            return HTMLRelationshipMenu.Actor(isViewer: false, relationship: Self.snapshot(.accepted, blocks: true))
        }, currentSession: { signedIn.session })

        #expect(await menu.actions(handle: "@ann").isEmpty)
        #expect(coordinator.snapshot(for: "actor") == (newAccountKnowsActor ? Self.snapshot(.pending) : nil))
        #expect(coordinator.blockedActorIDs.isEmpty)

        // The next menu asks again, for the new account.
        #expect(await menu.actions(handle: "@ann").map(\.title) == [Self.title("follow"), Self.title("block")])
    }

    @Test
    func aResetAloneAlsoDiscardsTheAnswer() async {
        let coordinator = ActorRelationshipCoordinator(service: RelationshipStub(result: .failure(.notAllowed)))
        let menu = HTMLRelationshipMenu(coordinator: coordinator, fetch: { _ in
            coordinator.reset()
            return HTMLRelationshipMenu.Actor(isViewer: false, relationship: Self.snapshot(.accepted))
        }, currentSession: { Self.first })

        #expect(await menu.actions(handle: "@ann").isEmpty)
        #expect(coordinator.snapshot(for: "actor") == nil)
    }

    @Test
    func aRememberedActorIsNotReusedForAnotherAccount() async {
        let coordinator = ActorRelationshipCoordinator(service: RelationshipStub(result: .failure(.notAllowed)))
        let signedIn = SignedInAccount(session: Self.first)
        let menu = HTMLRelationshipMenu(coordinator: coordinator, fetch: { _ in
            HTMLRelationshipMenu.Actor(isViewer: signedIn.session == Self.second, relationship: Self.snapshot(.none))
        }, currentSession: { signedIn.session })
        #expect(await menu.actions(handle: "@ann").count == 2)

        signedIn.session = Self.second
        coordinator.reset()
        coordinator.seed(Self.snapshot(.none), generation: coordinator.beginFetch())

        #expect(await menu.actions(handle: "@ann").isEmpty)
    }

    @Test
    func aTapBindsTheAccountBeforeAnythingElseRuns() async throws {
        var bindings = 0
        let coordinator = ActorRelationshipCoordinator(
            service: RelationshipStub(result: .success(Self.snapshot(.accepted))),
            currentBinding: {
                bindings += 1
                return AuthRequestCredentialBinding { _ in }
            }
        )
        let menu = HTMLRelationshipMenu(coordinator: coordinator, fetch: { _ in
            HTMLRelationshipMenu.Actor(isViewer: false, relationship: Self.snapshot(.none))
        })
        let follow = try #require(await menu.actions(handle: "@ann").first as? UIAction)

        follow.performWithSender(nil, target: nil)

        #expect(bindings == 1)
    }
}
