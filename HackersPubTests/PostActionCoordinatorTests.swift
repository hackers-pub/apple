import Foundation
@testable import HackersPub
import Testing

/// Records requests and answers them when the test says so.
@MainActor
private final class PostActionServiceStub: PostActionServicing {
    enum Request: Equatable {
        case share(Bool), bookmark(Bool), reaction(ReactionIdentity, Bool), delete, vote(questionID: String, [Int])
    }

    /// The account that requests are sent for.
    var liveToken: String?
    /// Set it where no request may arrive, so that one that does fails the test
    /// instead of blocking it.
    var answersAtOnce = false
    private(set) var requests: [Request] = []
    private var waiting: [CheckedContinuation<PostInteractionServerState?, any Error>?] = []
    private var arrivals: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []

    private func send(_ request: Request) async throws -> PostInteractionServerState? {
        // As `AuthInterceptor` does, before anything leaves the device.
        try #require(AuthRequestCredentialBinding.current).validate(liveToken)
        if answersAtOnce {
            requests.append(request)
            return nil
        }
        return try await withCheckedThrowingContinuation { continuation in
            requests.append(request)
            waiting.append(continuation)
            let ready = arrivals.filter { $0.count <= requests.count }
            arrivals.removeAll { $0.count <= requests.count }
            for arrival in ready {
                arrival.continuation.resume()
            }
        }
    }

    /// Returns once this many requests have arrived and can be answered.
    func waitForRequests(_ count: Int) async {
        guard requests.count < count else { return }
        await withCheckedContinuation { arrivals.append((count, $0)) }
    }

    /// Answers the request at this position in `requests`.
    func answer(_ index: Int, _ result: Result<PostInteractionServerState?, any Error>) async {
        await waitForRequests(index + 1)
        waiting[index]?.resume(with: result)
        waiting[index] = nil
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

    func vote(questionID: String, optionIndices: [Int]) async throws -> PollSnapshot {
        guard let poll = try await send(.vote(questionID: questionID, optionIndices))?.poll else {
            throw ServiceResponseError.unexpectedResponse
        }
        return poll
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
        let service = service
        service.liveToken = "A"
        coordinator = PostActionCoordinator(store: store, service: service) {
            let token = service.liveToken
            return AuthRequestCredentialBinding { liveToken in
                guard liveToken == token else { throw ServiceResponseError.notAuthenticated }
            }
        }
        entry = store.entry(for: Self.seed)
    }

    private static let seed = seed(ownHeart: true)

    private static func seed(ownHeart: Bool) -> PostInteractionSeed {
        PostInteractionSeed(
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
                    viewerHasReacted: ownHeart
                )
            ],
            poll: Self.poll(voted: false)
        )
    }

    /// A poll with three options. The vote is for the first and the last.
    private static func poll(voted: Bool) -> PollSnapshot {
        PollSnapshot(
            id: "poll",
            ends: "",
            closed: false,
            multiple: true,
            viewerHasVoted: voted,
            options: ["A", "B", "C"].enumerated().map { index, title in
                let isChosen = voted && index != 1
                return .init(index: index, title: title, votes: isChosen ? 1 : 0, viewerHasVoted: isChosen)
            },
            voters: voted ? 1 : 0
        )
    }

    /// Starts an action. On return it has run up to its first suspension, so an
    /// optimistic change is visible.
    private func start<Success: Sendable>(
        _ action: @escaping @MainActor () async -> Result<Success, UserFacingError>
    ) -> Task<Result<Success, UserFacingError>, Never> {
        Task.immediate { await action() }
    }

    private func category(_ result: Result<some Any, UserFacingError>) -> UserFacingError.Category? {
        if case let .failure(error) = result { error.category } else { nil }
    }

    @Test("Quick taps are sent in order and end in the last state")
    func tapsAreOrdered() async {
        let first = start { await coordinator.toggleShare(postID: "post") }
        #expect(entry.viewerHasShared)
        await service.waitForRequests(1)
        let second = start { await coordinator.toggleShare(postID: "post") }
        #expect(!entry.viewerHasShared)

        await service.answer(0, .success(.init(viewerHasShared: true, shares: 9)))
        #expect(category(await first.value) == nil)
        #expect(!entry.viewerHasShared)
        await service.answer(1, .success(.init(viewerHasShared: false, shares: 8)))
        #expect(category(await second.value) == nil)
        #expect(service.requests == [.share(true), .share(false)])
        #expect(entry.shares == 8)
    }

    @Test("A failure undoes only its own action")
    func failureIsIsolated() async {
        let share = start { await coordinator.toggleShare(postID: "post") }
        await service.waitForRequests(1)
        let bookmark = start { await coordinator.toggleBookmark(postID: "post") }
        await service.waitForRequests(2)
        #expect(service.requests == [.share(true), .bookmark(true)], "Different kinds do not wait")
        await service.answer(0, .failure(URLError(.notConnectedToInternet)))
        #expect(category(await share.value) == .offline)
        #expect(!entry.viewerHasShared)
        #expect(entry.shares == 5)
        #expect(entry.viewerHasBookmarked)
        await service.answer(1, .success(nil))
        #expect(category(await bookmark.value) == nil)
    }

    @Test("A row that goes away does not cancel its action")
    func callerCancellation() async {
        let share = start { await coordinator.toggleShare(postID: "post") }
        share.cancel()
        await service.answer(0, .success(nil))
        #expect(category(await share.value) == nil)
        #expect(entry.viewerHasShared)
    }

    @Test("A reaction is removed with the emoji it was added with")
    func reactionUsesServerEmoji() async {
        let removal = start {
            await coordinator.setReaction(.unicode("❤️"), on: "post", active: false)
        }
        #expect(entry.reactions == 0)
        await service.answer(0, .success(nil))
        #expect(category(await removal.value) == nil)
        #expect(service.requests == [.reaction(.unicode("❤"), false)])
        #expect(entry.reactionGroups == [])
    }

    @Test("Sign-out stops a waiting action and ignores the running one")
    func signOut() async {
        let running = start { await coordinator.toggleShare(postID: "post") }
        await service.waitForRequests(1)
        let waiting = start { await coordinator.toggleShare(postID: "post") }
        store.reset()
        await service.answer(0, .success(.init(viewerHasShared: true, shares: 6)))
        _ = await running.value
        #expect(category(await waiting.value) == .signedOut)
        #expect(service.requests == [.share(true)])
        #expect(!entry.viewerHasShared)
    }

    @Test("A post is marked deleted after the server confirms, once")
    func deletion() async {
        let first = start { await coordinator.delete(postID: "post") }
        let second = start { await coordinator.delete(postID: "post") }
        await service.waitForRequests(1)
        #expect(!entry.isDeleted)
        await service.answer(0, .failure(ServiceResponseError.notAllowed))
        #expect(category(await first.value) == .notAllowed)
        #expect(category(await second.value) == .notAllowed)
        #expect(service.requests == [.delete])
        #expect(!entry.isDeleted)

        let retry = start { await coordinator.delete(postID: "post") }
        await service.answer(1, .success(nil))
        #expect(category(await retry.value) == nil)
        #expect(entry.isDeleted)
    }

    @Test("A vote is sent once and shows the server's result")
    func voting() async {
        let empty = await coordinator.vote(questionID: "post", optionIndices: [])
        #expect(category(empty) == .invalidInput(field: nil))

        let vote = start { await coordinator.vote(questionID: "post", optionIndices: [2, 0, 2]) }
        let repeated = start { await coordinator.vote(questionID: "post", optionIndices: [1]) }
        await service.waitForRequests(1)
        #expect(entry.poll == Self.poll(voted: false))
        await service.answer(0, .success(.init(poll: Self.poll(voted: true))))
        #expect(await vote.value == .success(Self.poll(voted: true)))
        #expect(await repeated.value == .success(Self.poll(voted: true)))
        #expect(service.requests == [.vote(questionID: "post", [0, 2])])
        #expect(entry.poll == Self.poll(voted: true))
    }

    @Test("A new reaction keeps the picker's spelling next to another one")
    func addedReactionIsNotRespelled() async {
        store.seed(Self.seed(ownHeart: false), generation: store.beginFetch())
        let addition = start { await coordinator.setReaction(.unicode("❤️"), on: "post", active: true) }
        await service.answer(0, .success(nil))
        #expect(category(await addition.value) == nil)

        // Taking it back before the list is loaded again removes the same spelling.
        let removal = start { await coordinator.setReaction(.unicode("❤️"), on: "post", active: false) }
        await service.answer(1, .success(nil))
        #expect(category(await removal.value) == nil)
        #expect(service.requests == [.reaction(.unicode("❤️"), true), .reaction(.unicode("❤️"), false)])
        #expect(entry.reactions == 1)
    }

    @Test("Another account does not join the previous one's vote")
    func voteAcrossAccounts() async {
        let old = start { await coordinator.vote(questionID: "post", optionIndices: [0, 2]) }
        await service.waitForRequests(1)
        store.reset()
        service.liveToken = "B"
        let entry = store.entry(for: Self.seed)

        let new = start { await coordinator.vote(questionID: "post", optionIndices: [1]) }
        await service.waitForRequests(2)
        await service.answer(0, .success(.init(poll: Self.poll(voted: true))))
        #expect(category(await old.value) == .signedOut)
        #expect(entry.poll == Self.poll(voted: false))

        // The old request's cleanup leaves the new one in place, so this joins it.
        let joined = start { await coordinator.vote(questionID: "post", optionIndices: [1]) }
        await service.answer(1, .success(.init(poll: Self.poll(voted: true))))
        #expect(category(await new.value) == nil)
        #expect(category(await joined.value) == nil)
        #expect(service.requests.count == 2)
    }

    @Test("Another account does not join the previous one's deletion")
    func deletionAcrossAccounts() async {
        let old = start { await coordinator.delete(postID: "post") }
        await service.waitForRequests(1)
        store.reset()
        service.liveToken = "B"
        let entry = store.entry(for: Self.seed)

        let new = start { await coordinator.delete(postID: "post") }
        await service.waitForRequests(2)
        await service.answer(0, .success(nil))
        #expect(category(await old.value) == .signedOut)
        #expect(!entry.isDeleted)

        let joined = start { await coordinator.delete(postID: "post") }
        await service.answer(1, .failure(ServiceResponseError.notAllowed))
        #expect(category(await new.value) == .notAllowed)
        #expect(category(await joined.value) == .notAllowed)
        #expect(service.requests.count == 2)
    }

    @Test("Another account does not wait for the previous one's requests")
    func queueAcrossAccounts() async {
        let old = start { await coordinator.toggleShare(postID: "post") }
        await service.waitForRequests(1)
        store.reset()
        service.liveToken = "B"
        let entry = store.entry(for: Self.seed)
        let new = start { await coordinator.toggleShare(postID: "post") }
        await service.answer(1, .success(nil))
        #expect(category(await new.value) == nil)
        await service.answer(0, .failure(URLError(.timedOut)))
        #expect(category(await old.value) == .signedOut)
        #expect(entry.viewerHasShared)
    }

    @Test("Nothing is sent with a token that replaced the one of the person who acted")
    func accountSwitchBeforeSending() async {
        service.answersAtOnce = true
        let share = start { await coordinator.toggleShare(postID: "post") }
        let vote = start { await coordinator.vote(questionID: "post", optionIndices: [0]) }
        let deletion = start { await coordinator.delete(postID: "post") }
        service.liveToken = "B"
        #expect(category(await share.value) == .signedOut)
        #expect(category(await vote.value) == .signedOut)
        #expect(category(await deletion.value) == .signedOut)
        #expect(service.requests.isEmpty)
        #expect(!entry.viewerHasShared)
    }

    @Test("Nothing is sent after the store was reset")
    func resetBeforeSending() async {
        service.answersAtOnce = true
        let vote = start { await coordinator.vote(questionID: "post", optionIndices: [0]) }
        let deletion = start { await coordinator.delete(postID: "post") }
        store.reset()
        #expect(category(await vote.value) == .signedOut)
        #expect(category(await deletion.value) == .signedOut)
        #expect(service.requests.isEmpty)
    }
}
