import Foundation
@testable import HackersPub
import Testing

@MainActor
private final class ReactionServiceStub: PostActionServicing {
    private(set) var sent: [Bool] = []
    private(set) var reactions: [ReactionIdentity] = []
    var error: (any Error)?

    func setReaction(_ reaction: ReactionIdentity, active: Bool, postID _: String) async throws -> PostInteractionServerState? {
        try await receive(reaction, active)
    }

    private func receive(_ reaction: ReactionIdentity, _ active: Bool) async throws -> PostInteractionServerState? {
        reactions.append(reaction)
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

    private static func reactor(_ id: String) -> ReactorInfo {
        ReactorInfo(id: id, name: nil, handle: "@\(id)", avatarUrl: "")
    }

    private func response(hearts: Int, reacted: Bool) -> PostReactionDetails {
        PostReactionDetails(
            reactions: [
                ReactionGroupInfo(reaction: .unicode("🎉"), reactors: [], totalCount: 1),
                ReactionGroupInfo(
                    reaction: .unicode("❤️"),
                    reactors: [Self.reactor("a")],
                    totalCount: hearts,
                    nextCursor: "c1"
                )
            ],
            seed: Self.seed(hearts: hearts, reacted: reacted)
        )
    }

    private func toggle(isAuthenticated: Bool = true) async {
        await model.toggle(.unicode("❤️"), on: entry, isAuthenticated: isAuthenticated, actions: actions, store: store)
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
        #expect(model.failedReaction?.reaction == .unicode("❤️"))
        #expect(details.requestCount == 0)

        service.error = nil
        let retry = Task { await toggle() }
        await details.waitForRequests(1)
        #expect(model.failedReaction == nil)
        details.answer(0, .success(response(hearts: 3, reacted: true)))
        await retry.value
    }

    @Test("A custom reaction is taken back by the ID of its emoji")
    func customRemoval() async throws {
        let store = PostInteractionStore()
        let actions = PostActionCoordinator(store: store, service: service)
        var seed = Self.seed(hearts: 1, reacted: false)
        seed.reactionGroups?.append(ReactionGroupSnapshot(
            id: "custom:parrot", emoji: nil, customEmojiName: "party_parrot",
            customEmojiImageUrl: "https://example.com/parrot.png", totalCount: 2, viewerHasReacted: true
        ))
        let entry = store.entry(for: seed)
        let parrot = try #require(ReactionGroupIndex.otherGroups(in: entry.reactionGroups ?? []).first?.reaction)
        let model = ReactionSheetModel(fetch: { _ in throw CancellationError() })
        await model.toggle(parrot, on: entry, isAuthenticated: true, actions: actions, store: store)
        #expect(service.sent == [false])
        #expect(service.reactions == [.custom(
            id: "parrot", shortcode: "party_parrot", imageURL: URL(string: "https://example.com/parrot.png")
        )])
        #expect(entry.reactionGroups?.last?.totalCount == 1)
        #expect(entry.reactionGroups?.last?.viewerHasReacted == false)
    }

    @Test("Other emoji are offered only when the server would accept the tap")
    func otherGroups() {
        func group(_ emoji: String, reacted: Bool) -> ReactionGroupSnapshot {
            ReactionGroupSnapshot(
                id: "emoji:" + emoji, emoji: emoji, customEmojiName: nil, customEmojiImageUrl: nil, totalCount: 1,
                viewerHasReacted: reacted
            )
        }
        let groups = [group("❤", reacted: true), group("🦊", reacted: false), group("🐸", reacted: true)]
        #expect(ReactionGroupIndex.otherGroups(in: groups).map(\.emoji) == ["🐸"])
    }

    @Test("The people of one reaction load page by page")
    func reactorPages() async {
        var requests: [String] = []
        var results: [Result<ReactorsPage, any Error>] = [
            .failure(URLError(.timedOut)),
            .success(ReactorsPage(reactors: [Self.reactor("a"), Self.reactor("b")], nextCursor: "c2")),
            .success(ReactorsPage(reactors: [Self.reactor("c")], nextCursor: "c2"))
        ]
        let model = ReactionSheetModel(fetch: details.fetch) { postID, reaction, cursor in
            requests.append("\(postID) \(reaction.name) \(cursor)")
            return try results.removeFirst().get()
        }
        let load = Task { await model.load(postID: "post", store: store) }
        await details.waitForRequests(1)
        details.answer(0, .success(response(hearts: 3, reacted: false)))
        await load.value
        let hearts = "emoji:❤️"
        func ids() -> [String]? {
            model.reactions.first { $0.id == hearts }?.reactors.map(\.id)
        }

        await model.loadMoreReactors(of: "emoji:🎉", postID: "post")
        #expect(requests.isEmpty, "Everyone who used it is on screen")
        await model.loadMoreReactors(of: hearts, postID: "post")
        #expect(model.pageErrors[hearts]?.category == .timedOut)
        #expect(ids() == ["a"])
        await model.loadMoreReactors(of: hearts, postID: "post")
        #expect(model.pageErrors.isEmpty)
        #expect(ids() == ["a", "b"])
        await model.loadMoreReactors(of: hearts, postID: "post")
        await model.loadMoreReactors(of: hearts, postID: "post")
        #expect(ids() == ["a", "b", "c"])
        #expect(requests == ["post ❤️ c1", "post ❤️ c1", "post ❤️ c2"], "A cursor that repeats ends the list")
    }

    @Test("A page of a list that was loaded again meanwhile is dropped")
    func latePage() async {
        var page: CheckedContinuation<ReactorsPage, any Error>?
        let model = ReactionSheetModel(fetch: details.fetch) { _, _, _ in
            try await withCheckedThrowingContinuation { page = $0 }
        }
        for index in 0 ..< 2 {
            let load = Task { await model.load(postID: "post", store: store) }
            await details.waitForRequests(index + 1)
            details.answer(index, .success(response(hearts: 3, reacted: false)))
            await load.value
            if index == 0 {
                let more = Task.immediate { await model.loadMoreReactors(of: "emoji:❤️", postID: "post") }
                await expectEventually { page != nil }
                #expect(model.loadingGroupIDs == ["emoji:❤️"])
                _ = more
            }
        }
        #expect(model.loadingGroupIDs.isEmpty)
        page?.resume(returning: ReactorsPage(reactors: [Self.reactor("late")], nextCursor: nil))
        await runQueuedMainActorWork()
        #expect(model.reactions.first?.reactors.map(\.id) == ["a"])
        #expect(model.reactions.first?.nextCursor == "c1")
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
