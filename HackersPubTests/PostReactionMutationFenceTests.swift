@testable import HackersPub
import Foundation
import Testing

/// FUN-9: reaction-info reads must never commit while a reaction mutation is outstanding.
struct PostReactionMutationFenceTests {
    @Test(arguments: [PostReactionMutationOutcome.success, .failure, .cancelled])
    func readReturningBeforeMutationFinishesIsFenced(outcome: PostReactionMutationOutcome) throws {
        var coordinator = PostReactionRequestCoordinator(targetPostID: "post")
        let mutationToken = coordinator.beginMutation()
        let mutation = try #require(mutationToken)
        let readToken = coordinator.beginInfoLoad()
        let read = try #require(readToken)

        // The read returns first: the mutation is still in flight.
        #expect(!coordinator.shouldApply(read))
        #expect(coordinator.isCurrentInfoRequest(read))

        let completion = coordinator.finish(mutation, outcome: outcome)
        #expect(completion != .ignore)
        #expect(!coordinator.shouldApply(read))

        let freshReadToken = coordinator.beginInfoLoad()

        let freshRead = try #require(freshReadToken)
        #expect(coordinator.shouldApply(freshRead))
    }

    @Test(arguments: [PostReactionMutationOutcome.success, .failure, .cancelled])
    func readReturningAfterMutationFinishesIsRejected(outcome: PostReactionMutationOutcome) throws {
        var coordinator = PostReactionRequestCoordinator(targetPostID: "post")
        let mutationToken = coordinator.beginMutation()
        let mutation = try #require(mutationToken)
        let readToken = coordinator.beginInfoLoad()
        let read = try #require(readToken)

        let completion = coordinator.finish(mutation, outcome: outcome)
        #expect(completion != .ignore)

        // The read returns after the mutation settled; it still predates the settled state.
        #expect(!coordinator.shouldApply(read))
        let freshReadToken = coordinator.beginInfoLoad()
        let freshRead = try #require(freshReadToken)
        #expect(coordinator.shouldApply(freshRead))
    }

    @Test func fencedReadDoesNotOverwriteOptimisticReactionUntilSynchronizeRead() throws {
        var coordinator = PostReactionRequestCoordinator(targetPostID: "post")
        var state = PostEngagementState(post: Self.post(heartCount: 2, viewerHasReacted: false))
        let mutationToken = coordinator.beginMutation()
        let mutation = try #require(mutationToken)
        state.applyReaction(emoji: "❤️", adding: true)
        #expect(state.reactionsCount == 3)

        let readToken = coordinator.beginInfoLoad()

        let read = try #require(readToken)
        // Server snapshot taken before it processed the mutation.
        Self.commit(read, groups: [Self.heart(count: 2, viewerHasReacted: false)], into: &state, coordinator)
        #expect(state.reactionsCount == 3)
        #expect(state.reactionGroups.first?.viewerHasReacted == true)

        let mutationCompletion = coordinator.finish(mutation, outcome: .success)

        #expect(mutationCompletion == .synchronize)
        let synchronizeReadToken = coordinator.beginInfoLoad()
        let synchronizeRead = try #require(synchronizeReadToken)
        Self.commit(synchronizeRead, groups: [Self.heart(count: 3, viewerHasReacted: true)], into: &state, coordinator)
        #expect(state.reactionsCount == 3)
        #expect(state.reactionGroups.first?.viewerHasReacted == true)
    }

    @Test func coordinatorAdmitsOneOutstandingMutationPerTargetGeneration() throws {
        var coordinator = PostReactionRequestCoordinator(targetPostID: "post")
        let firstToken = coordinator.beginMutation()
        let first = try #require(firstToken)
        let concurrentMutation = coordinator.beginMutation()
        #expect(concurrentMutation == nil)
        _ = coordinator.finish(first, outcome: .success)
        let secondToken = coordinator.beginMutation()
        let second = try #require(secondToken)
        #expect(second.mutationID != first.mutationID)

        coordinator.reset(targetPostID: "post")
        let afterResetToken = coordinator.beginMutation()
        let afterReset = try #require(afterResetToken)
        coordinator.setTargetPostID("other")
        let readToken = coordinator.beginInfoLoad()
        let read = try #require(readToken)
        #expect(coordinator.shouldApply(read))
        let afterResetCompletion = coordinator.finish(afterReset, outcome: .success)
        #expect(afterResetCompletion == .ignore)
        #expect(coordinator.shouldApply(read))
    }

    @Test func bothViewsGateReactionInfoCommitsOnTheCoordinator() throws {
        for path in ["HackersPub/Views/PostView.swift", "HackersPub/Views/PostDetailView.swift"] {
            let source = try Self.source(path)
            let start = try #require(source.range(of: "private func fetchReactionInfos() async {"))
            let rest = source[start.upperBound...]
            let end = rest.range(of: "\n    private func ")?.lowerBound ?? rest.endIndex
            let body = rest[..<end]
            let gate = try #require(body.range(of: "shouldApply(request)"))
            let succeed = try #require(body.range(of: "reactionInfoState.succeed("))
            let reconcile = try #require(body.range(of: "reconcileReactions("))
            #expect(gate.upperBound < succeed.lowerBound)
            #expect(gate.upperBound < reconcile.lowerBound)
        }
    }

    private static func commit(
        _ read: PostReactionInfoRequest,
        groups: [ReactionGroupSnapshot],
        into state: inout PostEngagementState,
        _ coordinator: PostReactionRequestCoordinator
    ) {
        // Mirrors the apply guard in PostView/PostDetailView.fetchReactionInfos.
        guard coordinator.shouldApply(read) else { return }
        state.reconcileReactions(groups: groups, totalCount: groups.reduce(0) { $0 + $1.totalCount })
    }

    private static func heart(count: Int, viewerHasReacted: Bool) -> ReactionGroupSnapshot {
        ReactionGroupSnapshot(
            id: "heart",
            emoji: "❤️",
            customEmojiName: nil,
            customEmojiImageUrl: nil,
            totalCount: count,
            viewerHasReacted: viewerHasReacted
        )
    }

    private static func post(heartCount: Int, viewerHasReacted: Bool) -> StubEngagementPost {
        StubEngagementPost(
            id: "post",
            engagementStats: StubPostEngagementStats(replies: 0, reactions: heartCount, shares: 0, quotes: 0),
            reactionGroups: [heart(count: heartCount, viewerHasReacted: viewerHasReacted)]
        )
    }

    private static func source(_ relativePath: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(relativePath), encoding: .utf8)
    }
}
