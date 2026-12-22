import Apollo
import ApolloAPI
import Foundation
@testable import HackersPub
import Observation
import SwiftUI
import Testing
import UIKit

/// Mounts the production bookmark feed, with real post rows, in a window.
@Suite(.serialized)
@MainActor
struct BookmarkFeedContentScrollTests {
    @Test("DES-2: the visible bookmark stays in place when newer rows are inserted above it")
    func visibleRowStaysInPlaceWhenNewerRowsArrive() async throws {
        let existing = try await bookmarkEdges(100 ..< 130)
        let newer = try await bookmarkEdges(90 ..< 100)
        let feed = try MountedBookmarkFeed(edges: existing)
        defer { feed.dismantle() }
        let scrollView = try await feed.scrollView()

        let atTop = feed.snapshot()
        // Stops partway through a row, where a row-aligned restore would be visible.
        try await feed.scroll(scrollView, steps: 60, by: 23)
        let before = feed.snapshot()
        let offsetBefore = scrollView.contentOffset.y
        #expect(meanDifference(atTop, before) > 1, "The probe must notice when the feed moves")

        feed.model.show(newer + existing)
        try await feed.settle()

        #expect(scrollView.contentOffset.y > offsetBefore + 100, "Rows above must push the offset down")
        #expect(meanDifference(before, feed.snapshot()) < 0.5, "The rows on screen must not move")
    }
}

@Observable
@MainActor
private final class BookmarkFeedModel {
    private(set) var state = TimelineState<BookmarkEdge>()

    init(edges: [BookmarkEdge]) {
        show(edges)
    }

    /// Applies the edges as the controller applies a refreshed list.
    func show(_ edges: [BookmarkEdge]) {
        guard let request = state.beginRefresh() else { return }
        state.replaceFirstPage(
            edges,
            pageInfo: TimelinePageInfo(hasPreviousPage: false, hasNextPage: false, startCursor: nil, endCursor: nil),
            identifier: \.node.id,
            for: request
        )
        state.finish(request, outcome: .success)
    }
}

private struct BookmarkFeedHarness: View {
    let model: BookmarkFeedModel
    @State private var scrollPositionID: String?

    var body: some View {
        TimelineFeedContent(
            timelineState: model.state,
            scrollPositionID: $scrollPositionID,
            emptyText: .bookmarks,
            edgeID: \.node.id,
            post: \.node.fragments.postFields,
            sharer: { _ -> HackersPub.ActorFields? in nil },
            added: { _ in nil },
            retry: {},
            refresh: {},
            loadNewer: {},
            loadMore: {}
        )
    }
}

@MainActor
private final class MountedBookmarkFeed {
    private enum MountError: Error {
        case noWindowScene
        case scrollViewNotMounted
        case noDefaultsSuite
    }

    let model: BookmarkFeedModel
    private let controller: UIViewController
    private let window: UIWindow

    init(edges: [BookmarkEdge]) throws {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        guard let scene else { throw MountError.noWindowScene }

        let model = BookmarkFeedModel(edges: edges)
        let defaultsSuite = "BookmarkFeedContentScrollTests"
        guard let defaults = UserDefaults(suiteName: defaultsSuite) else { throw MountError.noDefaultsSuite }
        let auth = AuthManager(
            client: ApolloClient(
                networkTransport: OfflineNetworkTransport(),
                store: ApolloStore(cache: InMemoryNormalizedCache())
            ),
            sessionCredentialStore: TestSessionCredentialStore(values: [:]),
            sessionInvalidationStore: UserDefaultsSessionInvalidationStore(
                defaults: defaults,
                markerIDKey: "\(defaultsSuite).id",
                markerFingerprintKey: "\(defaultsSuite).fingerprint",
                legacyPendingKey: "\(defaultsSuite).pending"
            )
        )
        controller = UIHostingController(
            rootView: BookmarkFeedHarness(model: model)
                .environment(auth)
                .environment(NavigationCoordinator())
                .environment(ExternalURLRouter())
        )
        window = UIWindow(windowScene: scene)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        self.model = model
    }

    func scrollView() async throws -> UIScrollView {
        for _ in 0 ..< 120 {
            try await nextFrame()
            if let scrollView = firstScrollView(in: controller.view),
               scrollView.contentSize.height > scrollView.bounds.height {
                scrollView.showsVerticalScrollIndicator = false
                try await settle()
                return scrollView
            }
        }
        throw MountError.scrollViewNotMounted
    }

    /// Brackets the movement with the drag callbacks so SwiftUI treats it as the reader's own scroll.
    func scroll(_ scrollView: UIScrollView, steps: Int, by distance: CGFloat) async throws {
        scrollView.delegate?.scrollViewWillBeginDragging?(scrollView)
        for _ in 0 ..< steps {
            scrollView.contentOffset.y += distance
            try await nextFrame()
        }
        scrollView.delegate?.scrollViewDidEndDragging?(scrollView, willDecelerate: false)
        try await settle()
    }

    func settle() async throws {
        for _ in 0 ..< 30 {
            try await nextFrame()
        }
    }

    /// One grayscale byte per point of what the window shows.
    func snapshot() -> [UInt8] {
        let size = window.bounds.size
        let width = Int(size.width)
        let height = Int(size.height)
        var pixels = [UInt8](repeating: 0, count: width * height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            )
            if let image = image.cgImage {
                context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
        }
        return pixels
    }

    func dismantle() {
        window.rootViewController = nil
        window.isHidden = true
    }

    private func nextFrame() async throws {
        controller.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(17))
    }

    private func firstScrollView(in view: UIView) -> UIScrollView? {
        if let scrollView = view as? UIScrollView {
            return scrollView
        }
        return view.subviews.lazy.compactMap { self.firstScrollView(in: $0) }.first
    }
}

private func meanDifference(_ first: [UInt8], _ second: [UInt8]) -> Double {
    let total = zip(first, second).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
    return Double(total) / Double(max(first.count, 1))
}

/// Bookmarks whose text length, and so row height, differs from row to row.
private func bookmarkEdges(_ numbers: Range<Int>) async throws -> [BookmarkEdge] {
    let pageInfo: [String: Any] = [
        "__typename": "PageInfo",
        "hasPreviousPage": false,
        "hasNextPage": false
    ]
    let bookmarks: [String: Any] = [
        "__typename": "QueryBookmarksConnection",
        "edges": numbers.map(bookmarkEdge),
        "pageInfo": pageInfo
    ]
    let data = try JSONSerialization.data(withJSONObject: ["bookmarks": bookmarks])
    let response = try #require(JSONSerialization.jsonObject(with: data) as? JSONObject)
    return try await HackersPub.BookmarksQuery.Data(data: response).bookmarks.edges
}

private func bookmarkEdge(_ number: Int) -> [String: Any] {
    let text = String(repeating: "Bookmark number \(number). ", count: 1 + number * 7 % 11)
    let actor: [String: Any] = [
        "__typename": "Actor",
        "id": "actor-\(number)",
        "name": "Author \(number)",
        "handle": "@author\(number)@example.invalid",
        "avatarUrl": "https://example.invalid/avatar.png"
    ]
    let stats: [String: Any] = [
        "__typename": "PostEngagementStats",
        "replies": number,
        "reactions": 0,
        "shares": 0,
        "quotes": 0
    ]
    let mentions: [String: Any] = [
        "__typename": "PostMentionsConnection",
        "edges": [[String: Any]]()
    ]
    let node: [String: Any] = [
        "__typename": "Note",
        "id": "post-\(number)",
        "published": "2026-01-01T00:00:00.000Z",
        "content": "<p>\(text)</p>",
        "excerpt": text,
        "url": "https://example.invalid/\(number)",
        "iri": "https://example.invalid/\(number)",
        "sensitive": false,
        "rawVisibility": "PUBLIC",
        "viewerHasShared": false,
        "viewerHasBookmarked": true,
        "viewerCanShare": true,
        "viewerCanQuote": true,
        "viewerCanReply": true,
        "actor": actor,
        "media": [[String: Any]](),
        "engagementStats": stats,
        "reactionGroups": [[String: Any]](),
        "mentions": mentions
    ]
    return [
        "__typename": "QueryBookmarksConnectionEdge",
        "cursor": "cursor-\(number)",
        "node": node
    ]
}
