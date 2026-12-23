@_spi(Internal) import Apollo
@_spi(Internal) import ApolloAPI
import Foundation
@testable import HackersPub
import SwiftUI
import Testing
import UIKit

/// Answers with one post, and with the posts above it when the test says so.
@MainActor
private final class ThreadLoaderStub: PostDetailLoading {
    var pages: [PostDetailPage]
    private(set) var cursors: [String?] = []
    private(set) var postIDs: [String] = []
    private var waiting: [CheckedContinuation<PostAncestorPage, any Error>?] = []

    init(_ pages: PostDetailPage...) {
        self.pages = pages
    }

    func page(postID: String, repliesAfter _: String?) async throws -> PostDetailPage {
        try await find(postID)
    }

    private func find(_ postID: String) async throws -> PostDetailPage {
        try #require(pages.first { $0.post.id == postID })
    }

    func ancestors(ofPost postID: String, after cursor: String?) async throws -> PostAncestorPage {
        try await receive(postID, cursor)
    }

    private func receive(_ postID: String, _ cursor: String?) async throws -> PostAncestorPage {
        postIDs.append(postID)
        cursors.append(cursor)
        return try await withCheckedThrowingContinuation { waiting.append($0) }
    }

    func answer(_ index: Int, _ result: Result<PostAncestorPage, any Error>) {
        guard waiting.indices.contains(index) else {
            Issue.record("Request \(index) was never sent")
            return
        }
        waiting[index]?.resume(with: result)
        waiting[index] = nil
    }
}

/// Records a position in every frame that is handed over for display. Positions read at other times may never be shown.
@MainActor
private final class DisplayedFrames {
    private typealias AddHandler = @convention(c) (
        AnyObject, Selector, @escaping @convention(block) () -> Void, Int32
    ) -> Void

    private let selector = NSSelectorFromString("addCommitHandler:forPhase:")
    private let addHandler: AddHandler
    private let host: PostViewHost
    private let item: PostThreadItem
    private var observer: CFRunLoopObserver?
    private var isWaiting = false
    private(set) var positions: [CGFloat] = []
    /// The heights that the content had, to prove that something changed at all.
    private(set) var contentHeights: Set<CGFloat> = []

    init(of item: PostThreadItem, in host: PostViewHost) throws {
        self.host = host
        self.item = item
        let method = try #require(class_getClassMethod(CATransaction.self, selector))
        addHandler = unsafeBitCast(method_getImplementation(method), to: AddHandler.self)
        observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.afterWaiting.rawValue, true, 0) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.waitForCommit() }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }

    func stop() {
        CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .commonModes)
        observer = nil
    }

    private func waitForCommit() {
        guard !isWaiting else { return }
        isWaiting = true
        let afterCommit: Int32 = 2
        addHandler(CATransaction.self, selector, { [weak self] in
            MainActor.assumeIsolated { self?.record() }
        }, afterCommit)
    }

    private func record() {
        isWaiting = false
        guard observer != nil, let position = host.position(of: item) else { return }
        positions.append(position)
        contentHeights.insert(host.scrollView?.contentSize.height ?? 0)
    }
}

private extension PostViewHost {
    /// Where an item of the thread starts on screen.
    func position(of item: PostThreadItem) -> CGFloat? {
        func marker(in view: UIView) -> PostThreadMarkerView? {
            if let marker = view as? PostThreadMarkerView, marker.item == item { return marker }
            return view.subviews.lazy.compactMap(marker).first
        }
        return scrollView.flatMap(marker).map { $0.convert($0.bounds.origin, to: nil).y }
    }
}

/// How the height of a post changes once its text is prepared.
private enum ThreadTexts: CaseIterable {
    case short
    /// The first guess is at most 200 points.
    case long
    /// Only a part of the app follows the text size of a window, so prepared text is much shorter than the first guess.
    case shrinking

    var size: UIContentSizeCategory { self == .shrinking ? .accessibilityExtraExtraExtraLarge : .large }
}

@MainActor
@Suite("Posts above a reply", .serialized)
struct PostThreadTests {
    private let store = PostInteractionStore()
    private let relationships = ActorRelationshipCoordinator(service: NoRelationshipService())

    /// A post whose author has its name, with text of a length of its own.
    private static func post(
        _ id: String,
        sensitive: Bool = false,
        texts: ThreadTexts = .short
    ) async throws -> HackersPub.PostFields {
        let count = 3 + abs(id.unicodeScalars.reduce(0) { $0 + Int($1.value) }) % 20
        // New text each time: the app knows the height of a text that it has shown before.
        let text = "\(UUID().uuidString.prefix(4)) " + String(repeating: "Text of \(id). ", count: texts == .long ? count * 10 : count)
        let json = PostJSON.note(id, by: id)
            .replacing("<p>Body</p>", with: "<p>\(text)</p>")
            .replacing(#""sensitive": true"#, with: "\"sensitive\": \(sensitive)")
        return try await HackersPub.PostFields(data: PostJSON.object(json))
    }

    private static func ancestors(
        _ ids: [String],
        next: String? = nil,
        texts: ThreadTexts = .short
    ) async throws -> PostAncestorPage {
        var posts: [HackersPub.PostFields] = []
        for id in ids {
            try await posts.append(post(id, texts: texts))
        }
        return PostAncestorPage(posts: posts, nextCursor: next)
    }

    private static func page(replies: Int = 0, id: String = "reply") async throws -> PostDetailPage {
        var page = try await PostDetailPage(post: post(id, sensitive: true), parent: post("parent"))
        for index in 0 ..< replies {
            try await page.replies.append(post("answer\(index)"))
        }
        return page
    }

    private func model(_ loader: ThreadLoaderStub) -> PostDetailModel {
        PostDetailModel(loader: loader, store: store, relationships: relationships)
    }

    private func ids(_ model: PostDetailModel) -> [String] {
        model.ancestors.map(\.id)
    }

    @Test("Posts above load on demand, one page at a time, and show the oldest first")
    func order() async throws {
        let loader = try await ThreadLoaderStub(Self.page())
        let model = model(loader)
        await model.show("reply")
        #expect(loader.cursors.isEmpty, "Nothing loads before the top is on screen")

        model.loadAncestors()
        await expectEventually { loader.cursors.count == 1 }
        model.loadAncestors()
        #expect(loader.cursors.count == 1)
        try await loader.answer(0, .success(Self.ancestors(["parent", "b", "c"], next: "c1")))
        await expectEventually { ids(model) == ["c", "b"] }
        model.loadAncestors()
        await expectEventually { loader.cursors.count == 2 }
        #expect(ids(model) == ["c", "b"], "The parent is on screen already")
        #expect(loader.cursors == [nil, "c1"])
        #expect(loader.postIDs == ["reply", "reply"])
        #expect(store.entry(forID: "c") != nil)

        try await loader.answer(1, .success(Self.ancestors(["d"])))
        await expectEventually { model.ancestorLoader.phase == .exhausted }
        #expect(ids(model) == ["d", "c", "b"])
        model.loadAncestors()
        #expect(loader.cursors.count == 2)
    }

    @Test("A failure waits for the reader, and a post without a parent asks for nothing")
    func failure() async throws {
        let alone = try await PostDetailPage(post: Self.post("alone"))
        let loader = try await ThreadLoaderStub(Self.page(), alone)
        let model = model(loader)
        await model.show("alone")
        model.loadAncestors()
        #expect(model.ancestorLoader.phase == .idle)

        await model.show("reply")
        model.loadAncestors()
        await expectEventually { loader.cursors.count == 1 }
        loader.answer(0, .failure(URLError(.timedOut)))
        await expectEventually { model.ancestorLoader.phase != .loading(.first) }
        model.loadAncestors()
        #expect(loader.cursors.count == 1)
        model.ancestorLoader.retry()
        await expectEventually { loader.cursors.count == 2 }
        try await loader.answer(1, .success(Self.ancestors(["parent", "b"])))
        await expectEventually { ids(model) == ["b"] }
    }

    @Test("Another destination drops the posts above and their late answer")
    func destinationChange() async throws {
        let loader = try await ThreadLoaderStub(Self.page(), Self.page(id: "other"))
        let model = model(loader)
        await model.show("reply")
        model.loadAncestors()
        await expectEventually { loader.cursors.count == 1 }
        await model.show("other")
        try await loader.answer(0, .success(Self.ancestors(["parent", "late"])))
        await runQueuedMainActorWork()
        #expect(ids(model).isEmpty)
        model.loadAncestors()
        await expectEventually { loader.postIDs == ["reply", "other"] }
        loader.answer(1, .failure(CancellationError()))
    }

    @Test("A refresh keeps the posts above and renews them")
    func refresh() async throws {
        let loader = try await ThreadLoaderStub(Self.page())
        let model = model(loader)
        await model.show("reply")
        model.loadAncestors()
        await expectEventually { loader.cursors.count == 1 }
        try await loader.answer(0, .success(Self.ancestors(["parent", "b", "c"])))
        await expectEventually { ids(model) == ["c", "b"] }
        await model.load()
        #expect(ids(model) == ["c", "b"])
        await expectEventually { loader.cursors.count == 2 }
        try await loader.answer(1, .success(Self.ancestors(["parent", "b"])))
        await expectEventually { ids(model) == ["b"] }
    }

    @Test("Deleted and blocked posts above become unavailable in place")
    func unavailable() async throws {
        let loader = try await ThreadLoaderStub(Self.page())
        let model = model(loader)
        await model.show("reply")
        model.loadAncestors()
        await expectEventually { loader.cursors.count == 1 }
        try await loader.answer(0, .success(Self.ancestors(["parent", "b", "c", "d"])))
        await expectEventually { ids(model).count == 3 }
        let deletion = try #require(store.begin(.delete, on: "b"))
        store.commit(deletion, server: nil)
        relationships.seed(.blocked(actorID: "c"), generation: relationships.beginFetch())
        #expect(model.ancestors.map(model.isUnavailable) == [false, true, true])
    }

    // MARK: On screen

    private func mount(_ loader: ThreadLoaderStub, textSize: UIContentSizeCategory = .large) throws -> PostViewHost {
        try PostViewHost(
            NavigationStack {
                PostDetailView(postId: "reply", model: model(loader))
            },
            textSize: textSize,
            store: store
        )
    }

    /// The top of a post's author button on screen.
    private func position(of author: String, in host: PostViewHost) -> CGFloat? {
        host.buttons.first { $0.accessibilityLabel?.contains("@\(author)@example.com") == true }?.accessibilityFrame.minY
    }

    /// Expects that an item stays where it is in every displayed frame while something changes.
    private func expectStill(
        _ frames: DisplayedFrames,
        in host: PostViewHost,
        during change: () async throws -> Void
    ) async throws {
        // The frames before the change show where the item was.
        try await host.settleLayout()
        let before = try #require(frames.positions.last)
        try await change()
        // Rows settle their height over a few frames.
        try await host.settleLayout()
        frames.stop()
        let wrong = frames.positions.filter { abs($0 - before) >= 1 }
        #expect(wrong.isEmpty, "\(wrong.count) of \(frames.positions.count) frames: \(before) became \(wrong.prefix(5))")
    }

    private func expectStill(_ author: String, at before: CGFloat, in host: PostViewHost) async throws {
        try await host.settle { position(of: author, in: host).map { abs($0 - before) < 1 } == true }
        // Rows settle their height over a few frames.
        try await host.settleLayout()
        let now = try #require(position(of: author, in: host))
        #expect(abs(now - before) < 1, "\(author) moved from \(before) to \(now)")
    }

    @Test("Posts that appear above leave the reader's place alone in every frame", arguments: [0, 12], ThreadTexts.allCases)
    private func positionAtTheTop(replies: Int, texts: ThreadTexts) async throws {
        let loader = try await ThreadLoaderStub(Self.page(replies: replies))
        let host = try mount(loader, textSize: texts.size)
        defer { host.close() }
        try await host.settle { position(of: "parent", in: host) != nil && loader.cursors.count == 1 }
        try await host.settleLayout()
        let scrollView = try #require(host.scrollView)
        let offset = scrollView.contentOffset.y
        #expect(abs(offset + scrollView.adjustedContentInset.top) < 1, "The thread opens at its top")

        let first = try DisplayedFrames(of: .post("reply"), in: host)
        try await expectStill(first, in: host) {
            try await loader.answer(0, .success(Self.ancestors(["parent", "b", "c", "d"], next: "c1", texts: texts)))
            try await host.settle { scrollView.contentOffset.y > offset + 100 }
        }
        if texts != .short {
            #expect(first.contentHeights.count > 2, "No text changed its height, so this proves nothing")
        }
        #expect(loader.cursors.count == 1, "The next page waits until the reader scrolls up")

        // The reader scrolls to the top, where the next page is asked for.
        try await host.scroll(to: -scrollView.adjustedContentInset.top)
        try await host.settle { loader.cursors == [nil, "c1"] }
        try await host.settleLayout()
        try await expectStill(DisplayedFrames(of: .ancestor("d"), in: host), in: host) {
            try await loader.answer(1, .success(Self.ancestors(["e", "f"], texts: texts)))
            try await host.settle { scrollView.contentOffset.y > 100 }
        }
    }

    @Test("Posts that arrive while the reader is among the replies do not move them")
    func positionAmongReplies() async throws {
        let loader = try await ThreadLoaderStub(Self.page(replies: 12))
        let host = try mount(loader)
        defer { host.close() }
        try await host.settle { position(of: "parent", in: host) != nil && loader.cursors.count == 1 }
        try await host.settleLayout()
        try await host.scroll(to: 900)
        let height = host.windowBounds.height
        let visible = try #require((0 ..< 12).map { "answer\($0)" }.first {
            position(of: $0, in: host).map { $0 > 150 && $0 < height - 100 } == true
        })
        let before = try #require(position(of: visible, in: host))
        try await loader.answer(0, .success(Self.ancestors(["parent", "b", "c"])))
        let scrollView = try #require(host.scrollView)
        try await host.settle { scrollView.contentOffset.y > 1000 }
        try await expectStill(visible, at: before, in: host)
    }

    @Test("A reply that was answered offers its thread")
    func continueThread() async throws {
        // The JSON post reports one reply.
        let loader = try await ThreadLoaderStub(Self.page(replies: 1))
        let host = try mount(loader)
        defer { host.close() }
        try await host.settle { host.element(label: PostL10n.continueThread) != nil && loader.cursors.count == 1 }
        let button = try #require(host.element(label: PostL10n.continueThread))
        #expect(button.accessibilityFrame.height >= 43.99)
        #expect(button.accessibilityActivate())
        try await host.settle { !host.navigation.path.isEmpty }
        loader.answer(0, .failure(CancellationError()))
    }
}
