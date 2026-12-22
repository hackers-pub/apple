import Foundation
@testable import HackersPub
import Testing

@MainActor
private final class RelationshipServiceStub: ActorRelationshipServicing {
    private(set) var calls: [RelationshipAction] = []
    private var waiting: [CheckedContinuation<ActorRelationshipSnapshot, any Error>] = []

    @MainActor
    func perform(_ action: RelationshipAction, actorID _: String) async throws -> ActorRelationshipSnapshot {
        calls.append(action)
        return try await withCheckedThrowingContinuation { waiting.append($0) }
    }

    func answer(_ result: Result<ActorRelationshipSnapshot, any Error>) async {
        waiting.removeFirst().resume(with: result)
        await drain()
    }

    func drain() async {
        for _ in 0 ..< 20 {
            await Task.yield()
        }
    }
}

@MainActor
@Suite("Actor relationship coordinator")
struct ActorRelationshipCoordinatorTests {
    private let service = RelationshipServiceStub()
    private let coordinator: ActorRelationshipCoordinator
    private let entry: ActorRelationshipEntry

    init() {
        coordinator = ActorRelationshipCoordinator(service: service)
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

    private func start(
        _ action: RelationshipAction
    ) async -> Task<Result<ActorRelationshipSnapshot, UserFacingError>, Never> {
        let task = Task { await coordinator.perform(action, actorID: "actor") }
        await service.drain()
        return task
    }

    @Test("The server's answer is shown")
    func success() async {
        let follow = await start(.follow)
        #expect(entry.isPerformingAction)
        #expect(entry.snapshot == Self.relationship(.none), "Nothing changes before the server answers")
        await service.answer(.success(Self.relationship(.pending)))
        #expect(await follow.value == .success(Self.relationship(.pending)))
        #expect(entry.snapshot == Self.relationship(.pending))
        #expect(!entry.isPerformingAction)
        #expect(service.calls == [.follow])
    }

    @Test("A pending request can be cancelled")
    func cancelRequest() async {
        coordinator.seed(Self.relationship(.pending), generation: coordinator.beginFetch())
        #expect(entry.snapshot.primaryAction == .cancelRequest)
        let cancel = await start(.cancelRequest)
        await service.answer(.success(Self.relationship(.none)))
        #expect(await cancel.value == .success(Self.relationship(.none)))
        #expect(entry.snapshot.primaryAction == .follow)
    }

    @Test("A failed action changes nothing")
    func actionFailure() async {
        let block = await start(.block)
        await service.answer(.failure(ServiceResponseError.notAuthenticated))
        #expect(await block.value == .failure(.init(category: .signedOut, context: .relationship)))
        #expect(entry.snapshot == Self.relationship(.none))
        #expect(!entry.isPerformingAction)
        #expect(service.calls == [.block])
    }

    @Test("A double tap is sent once; another action waits its turn")
    func ordering() async {
        let first = await start(.follow)
        let second = await start(.follow)
        let block = await start(.block)
        #expect(service.calls == [.follow])
        await service.answer(.success(Self.relationship(.accepted, followsViewer: true)))
        #expect(entry.isPerformingAction)
        #expect(service.calls == [.follow, .block])
        await service.answer(.success(Self.relationship(.none, blocks: true)))
        #expect(entry.snapshot.primaryAction == .unblock)
        #expect(!entry.isPerformingAction)
        #expect(await first.value == second.value)
        #expect(await block.value == .success(Self.relationship(.none, blocks: true)))
    }

    @Test("A profile response older than an action does not undo it")
    func staleSeed() async {
        let generation = coordinator.beginFetch()
        let follow = await start(.follow)
        await service.answer(.success(Self.relationship(.accepted)))
        _ = await follow.value
        coordinator.seed(Self.relationship(.none), generation: generation)
        #expect(entry.snapshot == Self.relationship(.accepted))
        coordinator.seed(Self.relationship(.none), generation: coordinator.beginFetch())
        #expect(entry.snapshot == Self.relationship(.none))
    }

    @Test("Sign-out stops a waiting action and ignores the running one")
    func signOut() async {
        let follow = await start(.follow)
        let block = await start(.block)
        coordinator.reset()
        await service.answer(.success(Self.relationship(.accepted)))
        #expect(await block.value == .failure(.init(category: .signedOut, context: .relationship)))
        _ = await follow.value
        #expect(service.calls == [.follow])
        #expect(coordinator.snapshot(for: "actor") == nil)
        #expect(entry.snapshot == Self.relationship(.none))
    }
}
