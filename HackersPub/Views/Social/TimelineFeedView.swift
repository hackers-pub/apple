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
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
        .overlay(alignment: .top) {
            if controller.hasNewPosts {
                NewPostsButton(action: showNewPosts)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .default, value: controller.hasNewPosts)
        // Runs when the feed appears and when the app becomes active again.
        .task(id: scenePhase == .active) {
            if scenePhase == .active {
                await controller.checkForNewPosts()
            }
        }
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

    private func showNewPosts() {
        Task {
            await controller.showNewPosts()
        }
    }
}

private struct NewPostsButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(NSLocalizedString("timeline.newPosts", comment: "Shows the new posts"), systemImage: "arrow.up")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .glassEffect(.regular.tint(.accentColor).interactive(), in: .capsule)
                // Outside the capsule, so that it can be tapped easily without looking large.
                .minimumHitTarget()
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
        .accessibilityIdentifier("timeline.newPosts")
    }
}
