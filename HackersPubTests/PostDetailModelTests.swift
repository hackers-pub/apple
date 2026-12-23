@_spi(Internal) import Apollo
@_spi(Internal) import ApolloAPI
import Foundation
@testable import HackersPub
import Testing

/// Records requests and answers them when the test says so.
@MainActor
private final class DetailLoaderStub: PostDetailLoading {
    struct Request: Equatable {
        let postID: String
        var cursor: String?
    }

    private(set) var requests: [Request] = []
    private var waiting: [CheckedContinuation<PostDetailPage, any Error>?] = []

    func page(postID: String, repliesAfter cursor: String?) async throws -> PostDetailPage {
        try await receive(Request(postID: postID, cursor: cursor))
    }

    func ancestors(ofPost _: String, after _: String?) async throws -> PostAncestorPage {
        throw ServiceResponseError.unexpectedResponse
    }

    private func receive(_ request: Request) async throws -> PostDetailPage {
        requests.append(request)
        return try await withCheckedThrowingContinuation { waiting.append($0) }
    }

    func waitForRequests(_ count: Int) async {
        while requests.count < count {
            await Task.yield()
        }
    }

    func answer(_ index: Int, _ result: Result<PostDetailPage, any Error>) {
        waiting[index]?.resume(with: result)
        waiting[index] = nil
    }
}

private struct DeletingService: PostActionServicing {
    func setShared(_: Bool, postID _: String) async throws -> PostInteractionServerState? { nil }
    func setBookmarked(_: Bool, postID _: String) async throws -> PostInteractionServerState? { nil }
    func setReaction(_: ReactionIdentity, active _: Bool, postID _: String) async throws -> PostInteractionServerState? {
        nil
    }

    func delete(postID _: String) async throws {}
    func vote(questionID _: String, optionIndices _: [Int]) async throws -> PollSnapshot {
        throw ServiceResponseError.unexpectedResponse
    }
}

@MainActor
@Suite("Post detail model")
struct PostDetailModelTests {
    private let loader = DetailLoaderStub()
    private let store = PostInteractionStore()
    private let relationships = ActorRelationshipCoordinator(service: NoRelationshipService())
    private let model: PostDetailModel

    init() {
        model = PostDetailModel(loader: loader, store: store, relationships: relationships)
    }

    private func post(_ id: String, boosting original: String? = nil) async throws -> HackersPub.PostFields {
        let original = original.map { PostJSON.post(id: $0, sharedPost: nil) } ?? "null"
        return try await HackersPub.PostFields(data: PostJSON.object(PostJSON.post(id: id, sharedPost: original)))
    }

    private func page(
        _ id: String,
        boosting original: String? = nil,
        replies: [String] = [],
        next: String? = nil
    ) async throws -> PostDetailPage {
        var page = try await PostDetailPage(post: post(id, boosting: original), nextRepliesCursor: next)
        for reply in replies {
            try await page.replies.append(post(reply))
        }
        return page
    }

    /// Starts a request and waits until it reaches the loader.
    private func start(_ action: @escaping @MainActor () async -> Void) async -> Task<Void, Never> {
        let count = loader.requests.count
        let task = Task { await action() }
        await loader.waitForRequests(count + 1)
        return task
    }

    private func show(_ page: PostDetailPage) async {
        let load = await start { await model.show(page.post.id) }
        loader.answer(loader.requests.count - 1, .success(page))
        await load.value
    }

    private var replyIDs: [String] {
        model.visibleReplies.map(\.id)
    }

    @Test("Shows the post with its replies, and does not load it again on return")
    func load() async throws {
        try await show(page("A", replies: ["r1", "r2"], next: "c1"))
        #expect(model.post?.id == "A")
        #expect(replyIDs == ["r1", "r2"])
        #expect(model.hasMoreReplies)

        await model.show("A")
        #expect(loader.requests == [.init(postID: "A")])
    }

    @Test("A detail response updates the state that feed rows read")
    func seedsTheStore() async throws {
        let row = store.entry(for: PostInteractionSeed(
            postID: "A",
            actorID: "ada",
            viewerHasShared: true,
            viewerHasBookmarked: false,
            shares: 0,
            quotes: 0,
            replies: 0,
            reactions: 0
        ))
        try await show(page("A", replies: ["r1"]))
        #expect(!row.viewerHasShared)
        #expect(row.viewerHasBookmarked)
        #expect(row.shares == 2)
        #expect(store.entry(forID: "r1") != nil)
    }

    @Test("A new destination discards the old post at once, and its late responses")
    func destinationChange() async throws {
        try await show(page("A", replies: ["r1"], next: "c1"))
        let more = await start { await model.loadMoreReplies() }
        let refresh = await start { await model.load() }

        let next = await start { await model.show("B") }
        #expect(model.destinationID == "B")
        #expect(model.post == nil)
        #expect(replyIDs.isEmpty)
        #expect(!model.hasMoreReplies)
        #expect(!model.isLoadingMoreReplies)

        loader.answer(1, .failure(URLError(.timedOut)))
        try await loader.answer(2, .success(page("A", replies: ["late"])))
        await refresh.value
        await more.value
        #expect(model.post == nil)
        #expect(model.moreRepliesError == nil)
        #expect(replyIDs.isEmpty)

        try await loader.answer(3, .success(page("B")))
        await next.value
        #expect(model.post?.id == "B")
        #expect(replyIDs.isEmpty)
    }

    @Test("Only the post on screen can be deleted")
    func deletionTarget() async throws {
        func target() -> String? {
            model.post.flatMap {
                PostActionTargets(post: $0, isAuthenticated: true, viewerHandle: "@ada@example.com").deletablePostID
            }
        }
        try await show(page("A"))
        #expect(target() == "A")
        let next = await start { await model.show("B") }
        #expect(target() == nil, "Nothing can be deleted while the next post loads")
        try await loader.answer(1, .success(page("B")))
        await next.value
        #expect(target() == "B")
    }

    @Test("A failed first load can be repeated, and a cancelled one shows no error")
    func firstLoadFailure() async throws {
        let failed = await start { await model.show("A") }
        loader.answer(0, .failure(ServiceResponseError.notFound))
        await failed.value
        #expect(model.loadError?.category == .notFound)

        let cancelled = await start { await model.show("A") }
        loader.answer(1, .failure(CancellationError()))
        await cancelled.value
        #expect(model.loadError == nil)

        try await show(page("A"))
        #expect(model.post?.id == "A")
    }

    @Test("A failed refresh keeps the content")
    func refreshFailure() async throws {
        try await show(page("A", replies: ["r1"]))
        let refresh = await start { await model.load() }
        loader.answer(1, .failure(URLError(.notConnectedToInternet)))
        await refresh.value
        #expect(model.refreshError?.category == .offline)
        #expect(model.loadError == nil)
        #expect(replyIDs == ["r1"])

        model.isShowingRefreshError = false
        #expect(model.refreshError == nil)
    }

    @Test("A boost shows the original's thread")
    func boost() async throws {
        let load = await start { await model.show("boost") }
        try await loader.answer(0, .success(page("boost", boosting: "original", replies: ["wrong"], next: "wrong")))
        await loader.waitForRequests(2)
        #expect(model.post?.id == "boost", "The post appears before its replies")
        #expect(replyIDs.isEmpty)
        #expect(!model.hasMoreReplies)
        try await loader.answer(1, .success(page("original", replies: ["r1"], next: "c1")))
        await load.value
        #expect(replyIDs == ["r1"])

        let more = await start { await model.loadMoreReplies() }
        #expect(loader.requests.last == .init(postID: "original", cursor: "c1"))
        try await loader.answer(2, .success(page("original", replies: ["r2"])))
        await more.value
        #expect(replyIDs == ["r1", "r2"])
    }

    @Test("Leaving before a boost's replies arrive loads them on return")
    func cancelledBoost() async throws {
        let load = await start { await model.show("boost") }
        try await loader.answer(0, .success(page("boost", boosting: "original")))
        await loader.waitForRequests(2)
        load.cancel()
        loader.answer(1, .failure(CancellationError()))
        await load.value
        #expect(model.refreshError == nil)

        let again = await start { await model.show("boost") }
        #expect(loader.requests.last == .init(postID: "boost"))
        try await loader.answer(2, .success(page("boost", boosting: "original")))
        await loader.waitForRequests(4)
        try await loader.answer(3, .success(page("original", replies: ["r1"])))
        await again.value
        #expect(replyIDs == ["r1"])
    }

    @Test("More replies append once, and a failure can be retried from the same place")
    func moreReplies() async throws {
        try await show(page("A", replies: ["r1", "r2"], next: "c1"))
        let failed = await start { await model.loadMoreReplies() }
        await model.loadMoreReplies()
        #expect(loader.requests.count == 2, "One page at a time")
        loader.answer(1, .failure(URLError(.timedOut)))
        await failed.value
        #expect(model.moreRepliesError?.category == .timedOut)
        #expect(model.hasMoreReplies)

        let retry = await start { await model.loadMoreReplies() }
        #expect(loader.requests.last == .init(postID: "A", cursor: "c1"))
        #expect(model.moreRepliesError == nil)
        try await loader.answer(2, .success(page("A", replies: ["r2", "r3"])))
        await retry.value
        #expect(replyIDs == ["r1", "r2", "r3"])
        #expect(!model.hasMoreReplies)
    }

    @Test("A refresh replaces the list that a running page belongs to")
    func refreshDuringPaging() async throws {
        try await show(page("A", replies: ["r1"], next: "c1"))
        let more = await start { await model.loadMoreReplies() }
        let refresh = await start { await model.refreshReplies() }
        #expect(!model.isLoadingMoreReplies)
        try await loader.answer(2, .success(page("A", replies: ["r0"], next: "c0")))
        await refresh.value
        try await loader.answer(1, .success(page("A", replies: ["r2"])))
        await more.value
        #expect(replyIDs == ["r0"])
        #expect(model.hasMoreReplies)
    }

    private var isParentUnavailable: Bool {
        model.parent.map(model.isUnavailable) ?? false
    }

    @Test("A deleted parent becomes unavailable")
    func deletedParent() async throws {
        var page = try await page("A", replies: ["r1"])
        page.parent = try await post("parent")
        await show(page)
        #expect(!isParentUnavailable)

        let deletion = try #require(store.begin(.delete, on: "parent"))
        store.commit(deletion, server: nil)
        #expect(isParentUnavailable)
        #expect(replyIDs == ["r1"])
        #expect(!model.isPostDeleted)
    }

    @Test("Blocking an author hides their replies and parent, but not the reader's post")
    func blockedAuthor() async throws {
        var page = try await page("A", replies: ["r1"])
        page.parent = try await post("parent")
        await show(page)
        #expect(replyIDs == ["r1"])

        // Every post of the fixture is by this actor.
        relationships.seed(.blocked(actorID: "ada"), generation: relationships.beginFetch())
        #expect(replyIDs.isEmpty)
        #expect(isParentUnavailable)
        #expect(model.post?.id == "A")
        #expect(!model.isPostDeleted)
    }

    @Test("Replies asked for during a refresh load once it is done, from its cursor", arguments: [true, false])
    func pagingDuringRefresh(reloadsPost: Bool) async throws {
        try await show(page("A", replies: ["r1"], next: "old"))
        let refresh = await start { reloadsPost ? await model.load() : await model.refreshReplies() }
        Task.immediate { await model.loadMoreReplies() }
        #expect(loader.requests.count == 2, "The old cursor is not used")
        #expect(model.isLoadingMoreReplies)

        try await loader.answer(1, .success(page("A", replies: ["r3", "r2"], next: "new")))
        await refresh.value
        await loader.waitForRequests(3)
        #expect(loader.requests.last == .init(postID: "A", cursor: "new"))
        try await loader.answer(2, .success(page("A", replies: ["r1"])))
        await waitUntil { !model.isLoadingMoreReplies }
        #expect(replyIDs == ["r3", "r2", "r1"])
    }

    @Test("A failed or cancelled refresh allows paging again", arguments: [true, false])
    func pagingAfterFailedRefresh(isCancelled: Bool) async throws {
        try await show(page("A", replies: ["r2"], next: "old"))
        let error: any Error = isCancelled ? CancellationError() : URLError(.timedOut)
        let refresh = await start { await model.refreshReplies() }
        Task.immediate { await model.loadMoreReplies() }
        if isCancelled { refresh.cancel() }
        loader.answer(1, .failure(error))
        await refresh.value
        await loader.waitForRequests(3)
        #expect(loader.requests.last == .init(postID: "A", cursor: "old"))
        try await loader.answer(2, .success(page("A", replies: ["r1"], next: "older")))
        await waitUntil { !model.isLoadingMoreReplies }
        #expect(replyIDs == ["r2", "r1"])

        let more = await start { await model.loadMoreReplies() }
        #expect(loader.requests.last == .init(postID: "A", cursor: "older"))
        try await loader.answer(3, .success(page("A", replies: ["r0"])))
        await more.value
        #expect(replyIDs == ["r2", "r1", "r0"])
    }

    private func waitUntil(_ condition: () -> Bool) async {
        while !condition() {
            await Task.yield()
        }
    }

    @Test("Only a reply to this post refreshes the thread")
    func replyCreated() async throws {
        try await show(page("A"))
        await model.handle(.replyCreated(parentPostID: "other", replyPostID: "r1"))
        #expect(loader.requests.count == 1)
        let refresh = await start { await model.handle(.replyCreated(parentPostID: "A", replyPostID: "r1")) }
        try await loader.answer(1, .success(page("A", replies: ["r1"])))
        await refresh.value
        #expect(replyIDs == ["r1"])
    }

    @Test("Deletions from any screen reach the thread")
    func deletions() async throws {
        let actions = PostActionCoordinator(store: store, service: DeletingService())
        try await show(page("A", replies: ["r1", "r2"], next: "c1"))
        _ = await actions.delete(postID: "r1")
        #expect(replyIDs == ["r2"])
        #expect(model.deletedReplyCount == 1)
        #expect(!model.isPostDeleted)

        let counts = await start { await model.refreshCounts() }
        try await loader.answer(1, .success(page("A", replies: ["r2"])))
        await counts.value
        #expect(replyIDs == ["r2"])
        #expect(model.hasMoreReplies, "Updating the counts keeps the loaded list")

        _ = await actions.delete(postID: "A")
        #expect(model.isPostDeleted)
    }

    @Test("Asking for replies loads them only when they are missing")
    func missingReplies() async throws {
        try await show(page("A", replies: ["r1"]))
        await model.loadRepliesIfMissing()
        #expect(loader.requests.count == 1)

        try await show(page("B"))
        // The JSON post reports one reply.
        let replies = await start { await model.loadRepliesIfMissing() }
        try await loader.answer(2, .success(page("B", replies: ["r2"])))
        await replies.value
        #expect(replyIDs == ["r2"])
    }
}
