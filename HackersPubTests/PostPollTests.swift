@_spi(Internal) import Apollo
@_spi(Internal) import ApolloAPI
import Foundation
@testable import HackersPub
import SwiftUI
import Testing

/// Answers votes as the test says.
@MainActor
private final class VoteService: PostActionServicing {
    private(set) var votes: [[Int]] = []
    var result: Result<PollSnapshot, any Error> = .failure(ServiceResponseError.unexpectedResponse)

    func vote(questionID _: String, optionIndices: [Int]) async throws -> PollSnapshot {
        try await record(optionIndices)
    }

    private func record(_ indices: [Int]) async throws -> PollSnapshot {
        votes.append(indices)
        return try result.get()
    }

    func setShared(_: Bool, postID _: String) async throws -> PostInteractionServerState? { nil }
    func setBookmarked(_: Bool, postID _: String) async throws -> PostInteractionServerState? { nil }
    func setReaction(_: ReactionIdentity, active _: Bool, postID _: String) async throws -> PostInteractionServerState? {
        nil
    }

    func delete(postID _: String) async throws {}
}

@MainActor
private final class PollLookup {
    private(set) var count = 0
    var error: (any Error)? = URLError(.notConnectedToInternet)
    private let seed: PostInteractionSeed

    init(seed: PostInteractionSeed) {
        self.seed = seed
    }

    func fetch(_: String) async throws -> PostInteractionSeed {
        count += 1
        if let error { throw error }
        return seed
    }
}

@MainActor
@Suite("Polls", .serialized)
struct PostPollTests {
    private let store = PostInteractionStore()
    private let service = VoteService()
    private let actions: PostActionCoordinator

    init() {
        actions = PostActionCoordinator(
            store: store,
            service: service,
            currentBinding: { AuthRequestCredentialBinding(sessionToken: "token") }
        )
    }

    private nonisolated static func poll(
        votes: [Int] = [3, 1, 0],
        mine: Set<Int> = [],
        multiple: Bool = false,
        closed: Bool = false,
        voters: Int = 4,
        ends: String = "2999-01-01T00:00:00Z"
    ) -> PollSnapshot {
        PollSnapshot(
            id: "poll",
            ends: ends,
            closed: closed,
            multiple: multiple,
            viewerHasVoted: !mine.isEmpty,
            options: votes.enumerated().map { index, count in
                .init(index: index, title: "Option \(index)", votes: count, viewerHasVoted: mine.contains(index))
            },
            voters: voters
        )
    }

    private nonisolated static func seed(_ poll: PollSnapshot) -> PostInteractionSeed {
        PostInteractionSeed(
            postID: "question", actorID: "author", viewerHasShared: false, viewerHasBookmarked: false,
            shares: 0, quotes: 0, replies: 0, reactions: 0, reactionGroups: [], poll: poll
        )
    }

    @Test("One choice replaces another, unless the poll takes several")
    func choices() {
        let model = PollVoteModel()
        #expect(!model.canSubmit)
        model.choose(0, allowsMultiple: false)
        model.choose(2, allowsMultiple: false)
        #expect(model.selection == [2])
        model.choose(1, allowsMultiple: true)
        #expect(model.selection == [1, 2])
        model.choose(2, allowsMultiple: true)
        #expect(model.selection == [1])
    }

    @Test("A vote reaches every screen through the store")
    func vote() async {
        let entry = store.entry(for: Self.seed(Self.poll(multiple: true)))
        let model = PollVoteModel()
        await model.vote(questionID: "question", actions: actions)
        #expect(service.votes.isEmpty, "Nothing is chosen yet")

        model.choose(2, allowsMultiple: true)
        model.choose(0, allowsMultiple: true)
        #expect(service.votes.isEmpty, "A choice alone sends nothing")
        let answer = Self.poll(votes: [9, 1, 1], mine: [0, 2], multiple: true, voters: 10)
        service.result = .success(answer)
        await model.vote(questionID: "question", actions: actions)
        #expect(service.votes == [[0, 2]])
        #expect(entry.poll == answer)
        #expect(model.failure == nil)
    }

    @Test("A lost answer is never followed by another vote before the poll was looked up", arguments: [true, false])
    func lostAnswer(wasCounted: Bool) async {
        let entry = store.entry(for: Self.seed(Self.poll()))
        let current = wasCounted ? Self.poll(votes: [3, 2, 0], mine: [1], voters: 5) : Self.poll()
        let lookup = PollLookup(seed: Self.seed(current))
        let model = PollVoteModel(fetch: lookup.fetch)
        service.result = .failure(URLError(.networkConnectionLost))
        model.choose(1, allowsMultiple: false)
        await model.vote(questionID: "question", actions: actions)
        #expect(model.failure == .unconfirmed)
        #expect(entry.poll?.viewerHasVoted == false)

        await model.vote(questionID: "question", actions: actions)
        model.choose(0, allowsMultiple: false)
        #expect(service.votes == [[1]])
        #expect(model.selection == [1])
        #expect(lookup.count == 0)

        await model.refresh(questionID: "question", store: store)
        #expect(model.failure == .unconfirmed)
        #expect(model.refreshError?.category == .offline)

        lookup.error = nil
        await model.refresh(questionID: "question", store: store)
        #expect(model.failure == nil)
        #expect(model.refreshError == nil)
        #expect(entry.poll == current)
        #expect(service.votes.count == 1, "Looking a poll up never votes")
        #expect(model.canSubmit)
    }

    @Test("A refusal says whether the poll is over")
    func refusal() async {
        _ = store.entry(for: Self.seed(Self.poll()))
        for (error, failure) in [
            (ServiceResponseError.invalidInput(field: "questionId"), PollVoteModel.Failure.closed),
            (.notAllowed, .refused(UserFacingError(category: .notAllowed, context: .postAction)))
        ] {
            let model = PollVoteModel()
            service.result = .failure(error)
            model.choose(0, allowsMultiple: false)
            await model.vote(questionID: "question", actions: actions)
            #expect(model.failure == failure)
            #expect(model.acceptsChoices == !failure.needsRefresh)
        }
    }

    @Test("Shares are of the votes, or of the voters when each has several votes")
    func shares() {
        func shares(_ poll: PollSnapshot) -> [Double] {
            poll.options.map(poll.share)
        }
        #expect(shares(Self.poll()) == [0.75, 0.25, 0])
        #expect(shares(Self.poll(votes: [4, 2, 0], multiple: true)) == [1, 0.5, 0])
        #expect(shares(Self.poll(votes: [3, 1, 0], multiple: true, voters: 0)) == [0.75, 0.25, 0])
        #expect(shares(Self.poll(votes: [0, 0], voters: 0)) == [0, 0])
    }

    @Test("A poll is over at its end, even if the server said open earlier")
    func end() throws {
        let poll = Self.poll(ends: "2026-07-13T10:30:00Z")
        let end = try #require(DateFormatHelper.parseISO8601(poll.ends))
        #expect(!poll.isClosed(at: end.addingTimeInterval(-1)))
        #expect(poll.isClosed(at: end))
        #expect(Self.poll(closed: true).isClosed(at: .distantPast))
    }

    private func host(_ poll: PollSnapshot, textSize: UIContentSizeCategory = .large) throws -> PostViewHost {
        let entry = store.entry(for: Self.seed(poll))
        return try PostViewHost(
            PollView(entry: entry, authorHandle: "@author@example.com", actions: actions),
            width: 343,
            textSize: textSize
        )
    }

    @Test("Only the Vote button votes", arguments: [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge])
    func ballot(textSize: UIContentSizeCategory) async throws {
        let host = try host(Self.poll(), textSize: textSize)
        defer { host.close() }
        try await host.settle { host.buttons.count == 4 }
        #expect(host.element(label: PollL10n.chooseOne) != nil)
        #expect(host.buttons.allSatisfy { $0.accessibilityFrame.height >= 43.99 })
        let voteButton = try #require(host.element(label: PollL10n.vote))
        #expect(voteButton.accessibilityTraits.contains(.notEnabled))
        #expect(voteButton.accessibilityHint == PollL10n.voteIsFinal)

        #expect(host.element(label: "Option 1")?.accessibilityActivate() == true)
        try await host.settle { host.element(label: "Option 1")?.accessibilityTraits.contains(.selected) == true }
        #expect(service.votes.isEmpty)

        service.result = .success(Self.poll(votes: [3, 2, 0], mine: [1], voters: 5))
        #expect(host.element(label: PollL10n.vote)?.accessibilityActivate() == true)
        try await host.settle { host.buttons.isEmpty }
        #expect(service.votes == [[1]])
        let mine = try #require(host.element(label: "Option 1")?.accessibilityValue)
        #expect(mine.contains(0.4.formatted(.percent)))
        #expect(mine.contains(PollL10n.yourVote))
        #expect(host.element(label: "Option 0")?.accessibilityValue?.contains(PollL10n.yourVote) == false)
    }

    @Test("A closed poll shows its results and nothing to press")
    func closedPoll() async throws {
        let host = try host(Self.poll(closed: true, ends: "2026-07-13T10:30:00Z"))
        defer { host.close() }
        try await host.settle { host.element(label: "Option 0") != nil }
        #expect(host.buttons.isEmpty)
        let end = PollL10n.end("2026-07-13T10:30:00Z", isClosed: true)
        #expect(host.elements.contains { $0.accessibilityLabel?.hasSuffix(end) == true })
    }

    @Test("After a lost answer the button looks the poll up instead of voting")
    func lostAnswerOnScreen() async throws {
        let host = try host(Self.poll())
        defer { host.close() }
        try await host.settle { host.buttons.count == 4 }
        #expect(host.element(label: "Option 0")?.accessibilityActivate() == true)
        try await host.settle { host.element(label: PollL10n.vote)?.accessibilityTraits.contains(.notEnabled) == false }
        service.result = .failure(URLError(.timedOut))
        #expect(host.element(label: PollL10n.vote)?.accessibilityActivate() == true)
        try await host.settle { host.element(label: PollL10n.refresh) != nil }
        #expect(host.element(label: PollL10n.vote) == nil)
        #expect(service.votes == [[0]])
    }

    @Test("A feed row, a boost and a parent card show the poll; a sensitive one waits for the reader")
    func rows() async throws {
        let json = """
        {"__typename": "Poll", "id": "poll", "ends": "2999-07-13T10:30:00Z", "closed": false, "multiple": false,
         "viewerHasVoted": false, "voters": {"__typename": "PollVotersConnection", "totalCount": 1},
         "options": [{"__typename": "PollOption", "index": 0, "title": "Tea", "viewerHasVoted": false,
                      "votes": {"__typename": "PollOptionVotesConnection", "totalCount": 1}}]}
        """
        func question(_ id: String, shared: String? = "null") -> String {
            PostJSON.post(id: id, typename: "Question", poll: json, sharedPost: shared)
                .replacing(#""sensitive": true"#, with: #""sensitive": false"#)
        }
        let row = try await HackersPub.PostFields(data: PostJSON.object(question("q1")))
        let boost = try await HackersPub.PostFields(
            data: PostJSON.object(PostJSON.post(id: "boost", sharedPost: question("q2", shared: nil)))
        )
        let parent = try await HackersPub.PostFields(data: PostJSON.object(question("q3")))
        let sensitive = try await HackersPub.PostFields(
            data: PostJSON.object(PostJSON.post(id: "q4", typename: "Question", poll: json))
        )
        let host = try PostViewHost(
            VStack {
                PostView(post: row, contentRenderMode: .lightweightText)
                PostView(post: boost, contentRenderMode: .lightweightText)
                PostDetailParent(parent: parent, isUnavailable: false)
                PostView(post: sensitive, contentRenderMode: .lightweightText)
            },
            width: 361
        )
        defer { host.close() }
        func polls() -> Int {
            host.elements.count { $0.accessibilityLabel == "Tea" }
        }
        try await host.settle { polls() == 3 }
        let show = NSLocalizedString("sensitive.post.show", comment: "")
        #expect(host.element(label: show)?.accessibilityActivate() == true)
        try await host.settle { polls() == 4 }
    }
}
