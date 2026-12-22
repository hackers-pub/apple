import SwiftUI

struct TimelineEmptyText {
    let title: String
    let systemImage: String
    let description: String

    static let timeline = TimelineEmptyText(
        title: NSLocalizedString("timeline.empty.title", comment: "Empty timeline title"),
        systemImage: "text.line.first.and.arrowtriangle.forward",
        description: NSLocalizedString("timeline.empty.description", comment: "Empty timeline description")
    )
    static let explore = TimelineEmptyText(
        title: NSLocalizedString("explore.empty.title", comment: "Explore empty timeline title"),
        systemImage: "sparkles",
        description: NSLocalizedString("explore.empty.description", comment: "Explore empty timeline description")
    )
    static let bookmarks = TimelineEmptyText(
        title: NSLocalizedString("bookmarks.empty.title", comment: "No bookmarks title"),
        systemImage: "bookmark",
        description: NSLocalizedString("bookmarks.empty.description", comment: "Bookmarks empty")
    )
}

/// A feed of posts, connected to the controller that loads it. The controller
/// works only while this view is on screen.
struct TimelineFeedView<Edge>: View {
    @Bindable var controller: TimelineFeedController<Edge>
    let emptyText: TimelineEmptyText
    let edgeID: KeyPath<Edge, String>
    let post: (Edge) -> HackersPub.PostFields
    var sharer: (Edge) -> HackersPub.ActorFields? = { _ in nil }
    var added: (Edge) -> String? = { _ in nil }
    var initialLoadEnabled = true
    /// Whether the feed can contain posts that the viewer just wrote.
    var followsNewPosts = true

    var body: some View {
        TimelineFeedContent(
            timelineState: controller.visibleState,
            scrollPositionID: $controller.scrollPositionID,
            emptyText: emptyText,
            edgeID: edgeID,
            post: post,
            sharer: sharer,
            added: added,
            retry: controller.retry,
            refresh: controller.refresh,
            loadNewer: controller.loadNewer,
            loadMore: controller.loadMore
        )
        .task {
            await controller.supervise(initialLoadEnabled: initialLoadEnabled)
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("RefreshTimeline"))) { _ in
            if followsNewPosts {
                controller.requestRefresh()
            }
        }
        .onDisappear {
            controller.cancelAll()
        }
    }
}
