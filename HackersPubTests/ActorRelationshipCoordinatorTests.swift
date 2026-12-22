import Foundation
@testable import HackersPub
import Testing

/// Holds every request until the test answers it.
@MainActor
private final class RelationshipServiceStub: ActorRelationshipServicing {
    private(set) var calls: [RelationshipAction] = []
    private(set) var bindings: [AuthRequestCredentialBinding?] = []
    private var waiting: [CheckedContinuation<ActorRelationshipSnapshot, any Error>] = []

    @MainActor
    func perform(_ action: RelationshipAction, actorID _: String) async throws -> ActorRelationshipSnapshot {
        try await withCheckedThrowingContinuation { continuation in
            calls.append(action)
            bindings.append(AuthRequestCredentialBinding.current)
            waiting.append(continuation)
        }
    }

    /// Waits for the next request to arrive and answers it.
    func answer(_ result: Result<ActorRelationshipSnapshot, any Error>) async throws {
        await expectEventually { !waiting.isEmpty }
        try #require(!waiting.isEmpty)
        waiting.removeFirst().resume(with: result)
    }

    func waitForCalls(_ expected: [RelationshipAction]) async {
        await expectEventually { calls == expected }
    }
}

@MainActor
@Suite("Actor relationship coordinator")
struct ActorRelationshipCoordinatorTests {
    private typealias Answer = Result<ActorRelationshipSnapshot, UserFacingError>

    private let service = RelationshipServiceStub()
    private let coordinator: ActorRelationshipCoordinator
    private let entry: ActorRelationshipEntry

    init() {
        coordinator = ActorRelationshipCoordinator(
            service: service,
            currentBinding: { AuthRequestCredentialBinding(sessionToken: "alice") }
        )
        entry = coordinator.entry(for: Self.relationship(.none))
    }

    private static func relationship(
        _ followState: ViewerFollowState,
        followsViewer: Bool = false,
        blocks: Bool = false
    ) -> ActorRelationshipSnapshot {
        ActorRelationshipSnapshot(
            actorID: "actor",
            followState: followState,
            followsViewer: followsViewer,
            viewerBlocks: blocks
        )
    }

    private static let signedOut = Answer.failure(.init(category: .signedOut, context: .relationship))

    /// The action is registered when this returns, in the order of the calls.
    private func start(_ action: RelationshipAction) -> Task<Answer, Never> {
        Task.immediate { await coordinator.perform(action, actorID: "actor") }
    }

    @Test("The server's answer is shown")
    func success() async throws {
        let follow = start(.follow)
        await service.waitForCalls([.follow])
        #expect(entry.isPerformingAction)
        #expect(entry.snapshot == Self.relationship(.none), "Nothing changes before the server answers")
        try await service.answer(.success(Self.relationship(.pending)))
        #expect(await follow.value == .success(Self.relationship(.pending)))
        #expect(entry.snapshot == Self.relationship(.pending))
        #expect(!entry.isPerformingAction)
        #expect(service.calls == [.follow])
    }

    @Test("A pending request can be cancelled")
    func cancelRequest() async throws {
        coordinator.seed(Self.relationship(.pending), generation: coordinator.beginFetch())
        #expect(entry.snapshot.primaryAction == .cancelRequest)
        let cancel = start(.cancelRequest)
        try await service.answer(.success(Self.relationship(.none)))
        #expect(await cancel.value == .success(Self.relationship(.none)))
        #expect(entry.snapshot.primaryAction == .follow)
    }

    @Test("A failed action changes nothing")
    func actionFailure() async throws {
        let block = start(.block)
        try await service.answer(.failure(ServiceResponseError.notAllowed))
        #expect(await block.value == .failure(.init(category: .notAllowed, context: .relationship)))
        #expect(entry.snapshot == Self.relationship(.none))
        #expect(!entry.isPerformingAction)
        #expect(coordinator.blockedActorIDs.isEmpty)
        #expect(service.calls == [.block])
    }

    @Test("A double tap is sent once; another action waits its turn")
    func ordering() async throws {
        let first = start(.follow)
        let second = start(.follow)
        let block = start(.block)
        try await service.answer(.success(Self.relationship(.accepted, followsViewer: true)))
        #expect(await first.value == second.value)
        await service.waitForCalls([.follow, .block])
        #expect(entry.isPerformingAction)
        try await service.answer(.success(Self.relationship(.none, blocks: true)))
        #expect(await block.value == .success(Self.relationship(.none, blocks: true)))
        #expect(entry.snapshot.primaryAction == .unblock)
        #expect(!entry.isPerformingAction)
        #expect(service.calls == [.follow, .block])
    }

    @Test("A profile response older than an action does not undo it")
    func staleSeed() async throws {
        let generation = coordinator.beginFetch()
        let follow = start(.follow)
        try await service.answer(.success(Self.relationship(.accepted)))
        _ = await follow.value
        coordinator.seed(Self.relationship(.none), generation: generation)
        #expect(entry.snapshot == Self.relationship(.accepted))
        coordinator.seed(Self.relationship(.none), generation: coordinator.beginFetch())
        #expect(entry.snapshot == Self.relationship(.none))
    }

    @Test("Blocking and unblocking update the set that feeds observe")
    func blockedActors() async throws {
        let block = start(.block)
        try await service.answer(.success(Self.relationship(.none, blocks: true)))
        _ = await block.value
        #expect(coordinator.blockedActorIDs == ["actor"])

        let unblock = start(.unblock)
        try await service.answer(.success(Self.relationship(.none)))
        _ = await unblock.value
        #expect(coordinator.blockedActorIDs.isEmpty)

        coordinator.seed(Self.relationship(.none, blocks: true), generation: coordinator.beginFetch())
        #expect(coordinator.blockedActorIDs == ["actor"], "A block made elsewhere counts too")
        coordinator.reset()
        #expect(coordinator.blockedActorIDs.isEmpty)
    }

    @Test("A stale response neither blocks nor unblocks")
    func staleSeedKeepsBlockedActors() async throws {
        let beforeBlock = coordinator.beginFetch()
        let block = start(.block)
        try await service.answer(.success(Self.relationship(.none, blocks: true)))
        _ = await block.value
        coordinator.seed(Self.relationship(.none), generation: beforeBlock)
        #expect(coordinator.blockedActorIDs == ["actor"])

        let beforeUnblock = coordinator.beginFetch()
        let unblock = start(.unblock)
        try await service.answer(.success(Self.relationship(.none)))
        _ = await unblock.value
        coordinator.seed(Self.relationship(.none, blocks: true), generation: beforeUnblock)
        #expect(coordinator.blockedActorIDs.isEmpty)
    }

    @Test("An unchanged relationship does not wake the feeds")
    func unchangedSeedDoesNotNotify() {
        coordinator.seed(Self.relationship(.none, blocks: true), generation: coordinator.beginFetch())
        let probe = ChangeProbe()
        withObservationTracking {
            _ = coordinator.blockedActorIDs
        } onChange: {
            MainActor.assumeIsolated { probe.changed = true }
        }
        coordinator.seed(Self.relationship(.accepted, blocks: true), generation: coordinator.beginFetch())
        #expect(!probe.changed)
        coordinator.seed(Self.relationship(.accepted), generation: coordinator.beginFetch())
        #expect(probe.changed)
    }

    @Test("Sign-out fails the running and the waiting action and clears what views still show")
    func signOut() async throws {
        coordinator.seed(
            Self.relationship(.accepted, followsViewer: true, blocks: true),
            generation: coordinator.beginFetch()
        )
        let follow = start(.follow)
        let block = start(.block)
        await service.waitForCalls([.follow])
        coordinator.reset()
        #expect(entry.snapshot == Self.relationship(.none))
        #expect(!entry.isPerformingAction)

        try await service.answer(.success(Self.relationship(.accepted)))
        #expect(await follow.value == Self.signedOut)
        #expect(await block.value == Self.signedOut)
        #expect(service.calls == [.follow])
        #expect(coordinator.snapshot(for: "actor") == nil)
        #expect(entry.snapshot == Self.relationship(.none))
    }

    @Test("The same action after a sign-out is a new request")
    func noJoinAcrossReset() async throws {
        let old = start(.follow)
        await service.waitForCalls([.follow])
        coordinator.reset()
        let new = start(.follow)
        await service.waitForCalls([.follow, .follow])
        try await service.answer(.success(Self.relationship(.accepted)))
        try await service.answer(.success(Self.relationship(.pending)))
        #expect(await old.value == Self.signedOut)
        #expect(await new.value == .success(Self.relationship(.pending)))
    }

    @Test("A waiting action stays tied to the account that asked for it")
    func credentialBinding() async throws {
        let account = LiveAccount()
        let coordinator = ActorRelationshipCoordinator(
            service: service,
            currentBinding: { AuthRequestCredentialBinding(sessionToken: account.token) }
        )
        let follow = Task.immediate { await coordinator.perform(.follow, actorID: "actor") }
        let block = Task.immediate { await coordinator.perform(.block, actorID: "actor") }
        await service.waitForCalls([.follow])
        account.token = "bob"
        try await service.answer(.success(Self.relationship(.accepted)))
        await service.waitForCalls([.follow, .block])
        try await service.answer(.success(Self.relationship(.none, blocks: true)))
        _ = await follow.value
        _ = await block.value

        for binding in service.bindings {
            let binding = try #require(binding)
            #expect(throws: Never.self) { try binding.validate("alice") }
            #expect(throws: ServiceResponseError.self) { try binding.validate("bob") }
        }
        #expect(service.bindings.count == 2)
    }
}

@MainActor
private final class ChangeProbe {
    var changed = false
}

@MainActor
private final class LiveAccount {
    var token = "alice"
}
