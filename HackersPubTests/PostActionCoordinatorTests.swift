import Foundation
@testable import HackersPub
import Testing

/// Records requests and answers them when the test says so.
@MainActor
private final class PostActionServiceStub: PostActionServicing {
    enum Request: Equatable {
        case share(Bool), bookmark(Bool), reaction(ReactionIdentity, Bool), delete, vote([Int])
    }

    private(set) var requests: [Request] = []
    private var waiting: [CheckedContinuation<PostInteractionServerState?, any Error>] = []

    private func send(_ request: Request) async throws -> PostInteractionServerState? {
        requests.append(request)
        return try await withCheckedThrowingContinuation { waiting.append($0) }
    }

    func setShared(_ isShared: Bool, postID _: String) async throws -> PostInteractionServerState? {
        try await send(.share(isShared))
    }

    func setBookmarked(_ isBookmarked: Bool, postID _: String) async throws -> PostInteractionServerState? {
        try await send(.bookmark(isBookmarked))
    }

    func setReaction(
        _ reaction: ReactionIdentity,
        active: Bool,
        postID _: String
    ) async throws -> PostInteractionServerState? {
        try await send(.reaction(reaction, active))
    }

    func delete(postID _: String) async throws {
        _ = try await send(.delete)
    }

    func vote(questionID _: String, optionIndices: [Int]) async throws -> PollSnapshot {
        guard let poll = try await send(.vote(optionIndices))?.poll else {
            throw ServiceResponseError.unexpectedResponse
        }
        return poll
    }

    func answer(_ result: Result<PostInteractionServerState?, any Error>) async {
        waiting.removeFirst().resume(with: result)
        await drainMainActor()
    }
}

@MainActor
private func drainMainActor() async {
    for _ in 0 ..< 20 {
        await Task.yield()
    }
}

@MainActor
@Suite("Post action coordinator")
struct PostActionCoordinatorTests {
    private let store = PostInteractionStore()
    private let service = PostActionServiceStub()
    private let coordinator: PostActionCoordinator
    private let entry: PostInteractionEntry

    init() {
        coordinator = PostActionCoordinator(store: store, service: service)
        entry = store.entry(for: PostInteractionSeed(
            postID: "post",
            actorID: "actor",
            viewerHasShared: false,
            viewerHasBookmarked: false,
            shares: 5,
            quotes: 0,
            replies: 0,
            reactions: 1,
            reactionGroups: [
                ReactionGroupSnapshot(
                    id: "emoji:❤",
                    emoji: "❤",
                    customEmojiName: nil,
                    customEmojiImageUrl: nil,
                    totalCount: 1,
                    viewerHasReacted: true
                )
            ],
            poll: Self.poll(voted: false)
        ))
    }

    private static func poll(voted: Bool) -> PollSnapshot {
        PollSnapshot(
            id: "poll",
            ends: "",
            closed: false,
            multiple: true,
            viewerHasVoted: voted,
            options: [.init(index: 0, title: "A", votes: voted ? 1 : 0, viewerHasVoted: voted)],
            voters: voted ? 1 : 0
        )
    }

    /// Starts an action and lets it reach the service.
    private func start<Success: Sendable>(
        _ action: @escaping @MainActor () async -> Result<Success, UserFacingError>
    ) async -> Task<Result<Success, UserFacingError>, Never> {
        let task = Task { await action() }
        await drainMainActor()
        return task
    }

    private func category(_ result: Result<some Any, UserFacingError>) -> UserFacingError.Category? {
        if case let .failure(error) = result { error.category } else { nil }
    }

    @Test("Quick taps are sent in order and end in the last state")
    func tapsAreOrdered() async {
        let first = await start { await coordinator.toggleShare(postID: "post") }
        #expect(entry.viewerHasShared)
        let second = await start { await coordinator.toggleShare(postID: "post") }
        #expect(!entry.viewerHasShared)
        #expect(service.requests == [.share(true)], "The second request waits for the first")

        await service.answer(.success(.init(viewerHasShared: true, shares: 9)))
        #expect(!entry.viewerHasShared)
        #expect(service.requests == [.share(true), .share(false)])
        await service.answer(.success(.init(viewerHasShared: false, shares: 8)))
        #expect(entry.shares == 8)
        #expect(category(await first.value) == nil)
        #expect(category(await second.value) == nil)
    }

    @Test("A failure undoes only its own action")
    func failureIsIsolated() async {
        let share = await start { await coordinator.toggleShare(postID: "post") }
        let bookmark = await start { await coordinator.toggleBookmark(postID: "post") }
        #expect(service.requests == [.share(true), .bookmark(true)], "Different kinds do not wait")
        await service.answer(.failure(URLError(.notConnectedToInternet)))
        #expect(!entry.viewerHasShared)
        #expect(entry.shares == 5)
        #expect(entry.viewerHasBookmarked)
        await service.answer(.success(nil))
        #expect(category(await share.value) == .offline)
        #expect(category(await bookmark.value) == nil)
    }

    @Test("A row that goes away does not cancel its action")
    func callerCancellation() async {
        let share = await start { await coordinator.toggleShare(postID: "post") }
        share.cancel()
        await drainMainActor()
        await service.answer(.success(nil))
        #expect(entry.viewerHasShared)
        #expect(category(await share.value) == nil)
    }

    @Test("A reaction is removed with the emoji it was added with")
    func reactionUsesServerEmoji() async {
        let removal = await start {
            await coordinator.setReaction(.unicode("❤️"), on: "post", active: false)
        }
        #expect(service.requests == [.reaction(.unicode("❤"), false)])
        #expect(entry.reactions == 0)
        await service.answer(.success(nil))
        #expect(category(await removal.value) == nil)
        #expect(entry.reactionGroups == [])
    }

    @Test("Sign-out stops a waiting action and ignores the running one")
    func signOut() async {
        let running = await start { await coordinator.toggleShare(postID: "post") }
        let waiting = await start { await coordinator.toggleShare(postID: "post") }
        store.reset()
        await service.answer(.success(.init(viewerHasShared: true, shares: 6)))
        #expect(service.requests == [.share(true)])
        #expect(category(await waiting.value) == .signedOut)
        _ = await running.value
        #expect(!entry.viewerHasShared)
    }

    @Test("A post is marked deleted after the server confirms, once")
    func deletion() async {
        let first = await start { await coordinator.delete(postID: "post") }
        let second = await start { await coordinator.delete(postID: "post") }
        #expect(!entry.isDeleted)
        #expect(service.requests == [.delete])
        await service.answer(.failure(ServiceResponseError.notAllowed))
        #expect(!entry.isDeleted)
        #expect(category(await first.value) == .notAllowed)
        #expect(category(await second.value) == .notAllowed)

        let retry = await start { await coordinator.delete(postID: "post") }
        await service.answer(.success(nil))
        #expect(entry.isDeleted)
        #expect(category(await retry.value) == nil)
    }

    @Test("A vote is sent once and shows the server's result")
    func voting() async {
        let empty = await coordinator.vote(questionID: "post", optionIndices: [])
        #expect(category(empty) == .invalidInput(field: nil))

        let vote = await start { await coordinator.vote(questionID: "post", optionIndices: [2, 0, 2]) }
        let repeated = await start { await coordinator.vote(questionID: "post", optionIndices: [1]) }
        #expect(service.requests == [.vote([0, 2])])
        #expect(entry.poll == Self.poll(voted: false))
        await service.answer(.success(.init(poll: Self.poll(voted: true))))
        #expect(entry.poll == Self.poll(voted: true))
        #expect(await vote.value == .success(Self.poll(voted: true)))
        #expect(await repeated.value == .success(Self.poll(voted: true)))
    }
}
