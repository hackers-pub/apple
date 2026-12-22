import Foundation
@testable import HackersPub
import Testing

@MainActor
private final class ReactionServiceStub: PostActionServicing {
    private(set) var sent: [Bool] = []
    var error: (any Error)?

    func setReaction(_: ReactionIdentity, active: Bool, postID _: String) async throws -> PostInteractionServerState? {
        try await receive(active)
    }

    private func receive(_ active: Bool) async throws -> PostInteractionServerState? {
        sent.append(active)
        if let error { throw error }
        return nil
    }

    func setShared(_: Bool, postID _: String) async throws -> PostInteractionServerState? { nil }
    func setBookmarked(_: Bool, postID _: String) async throws -> PostInteractionServerState? { nil }
    func delete(postID _: String) async throws {}
    func vote(questionID _: String, optionIndices _: [Int]) async throws -> PollSnapshot {
        throw ServiceResponseError.unexpectedResponse
    }
}

@MainActor
private final class DetailsStub {
    private(set) var requestCount = 0
    private var waiting: [CheckedContinuation<PostReactionDetails, any Error>?] = []

    func fetch(_: String) async throws -> PostReactionDetails {
        requestCount += 1
        return try await withCheckedThrowingContinuation { waiting.append($0) }
    }

    func waitForRequests(_ count: Int) async {
        while requestCount < count {
            await Task.yield()
        }
    }

    func answer(_ index: Int, _ result: Result<PostReactionDetails, any Error>) {
        waiting[index]?.resume(with: result)
        waiting[index] = nil
    }
}

@MainActor
@Suite("Reaction sheet model")
struct ReactionSheetModelTests {
    private let store = PostInteractionStore()
    private let service = ReactionServiceStub()
    private let details = DetailsStub()
    private let actions: PostActionCoordinator
    private let model: ReactionSheetModel
    private let entry: PostInteractionEntry

    init() {
        actions = PostActionCoordinator(store: store, service: service)
        model = ReactionSheetModel(fetch: details.fetch)
        entry = store.entry(for: Self.seed(hearts: 2, reacted: false))
    }

    private static func seed(hearts: Int, reacted: Bool) -> PostInteractionSeed {
        PostInteractionSeed(
            postID: "post",
            actorID: "actor",
            viewerHasShared: false,
            viewerHasBookmarked: false,
            shares: 0,
            quotes: 0,
            replies: 0,
            reactions: hearts,
            reactionGroups: [
                ReactionGroupSnapshot(
                    id: "emoji:❤️",
                    emoji: "❤️",
                    customEmojiName: nil,
                    customEmojiImageUrl: nil,
                    totalCount: hearts,
                    viewerHasReacted: reacted
                )
            ]
        )
    }

    private func response(hearts: Int, reacted: Bool) -> PostReactionDetails {
        PostReactionDetails(
            reactions: [
                ReactionGroupInfo(emoji: "🎉", customEmojiUrl: nil, reactors: [], totalCount: 1),
                ReactionGroupInfo(emoji: "❤️", customEmojiUrl: nil, reactors: [], totalCount: hearts)
            ],
            seed: Self.seed(hearts: hearts, reacted: reacted)
        )
    }

    private func toggle(isAuthenticated: Bool = true) async {
        await model.toggle("❤️", on: entry, isAuthenticated: isAuthenticated, actions: actions, store: store)
    }

    @Test("A list loaded before a reaction does not undo it")
    func earlierLoad() async {
        let earlier = Task { await model.load(postID: "post", store: store) }
        await details.waitForRequests(1)
        let reaction = Task { await toggle() }
        await details.waitForRequests(2)
        #expect(service.sent == [true])

        details.answer(1, .success(response(hearts: 3, reacted: true)))
        await reaction.value
        details.answer(0, .success(response(hearts: 2, reacted: false)))
        await earlier.value

        #expect(entry.reactions == 3)
        #expect(entry.reactionGroups?.first?.viewerHasReacted == true)
        #expect(model.reactions.map(\.totalCount) == [3, 1])
        #expect(!model.isLoading)
    }

    @Test("A second tap removes the reaction")
    func removal() async {
        for index in 0 ..< 2 {
            let reaction = Task { await toggle() }
            await details.waitForRequests(index + 1)
            details.answer(index, .success(response(hearts: 3 - index, reacted: index == 0)))
            await reaction.value
        }
        #expect(service.sent == [true, false])
        #expect(entry.reactions == 2)
    }

    @Test("A failed reaction is undone and names the emoji to retry")
    func failedReaction() async {
        service.error = URLError(.notConnectedToInternet)
        await toggle()
        #expect(entry.reactions == 2)
        #expect(model.failedReaction?.emoji == "❤️")
        #expect(details.requestCount == 0)

        service.error = nil
        let retry = Task { await toggle() }
        await details.waitForRequests(1)
        #expect(model.failedReaction == nil)
        details.answer(0, .success(response(hearts: 3, reacted: true)))
        await retry.value
    }

    @Test("Guests are asked to sign in")
    func guest() async {
        await toggle(isAuthenticated: false)
        #expect(service.sent.isEmpty)
        #expect(model.failedReaction?.message == ReactionL10n.signInRequired)
    }

    @Test("A failed load keeps the list, and a cancelled one shows no error")
    func failedLoad() async {
        for (index, result) in [
            Result<PostReactionDetails, any Error>.success(response(hearts: 2, reacted: false)),
            .failure(URLError(.timedOut)),
            .failure(CancellationError())
        ].enumerated() {
            let load = Task { await model.load(postID: "post", store: store) }
            await details.waitForRequests(index + 1)
            details.answer(index, result)
            await load.value
            #expect(model.reactions.count == 2)
            #expect(model.loadError?.category == (index == 1 ? .timedOut : nil))
            #expect(!model.isLoading)
        }
    }
}
