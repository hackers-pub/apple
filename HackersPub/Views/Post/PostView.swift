import SwiftUI

/// A post in a feed.
struct PostView<P: PostProtocol & ReactionCapablePostProtocol>: View
    where P.SharedPostType: ReactionCapablePostProtocol {
    let post: P
    let timelineSharer: (any ActorProtocol)?
    let timelineAdded: String?
    let showAuthor: Bool
    let disableNavigation: Bool
    let enableSneakPeek: Bool
    let contentRenderMode: HTMLContentRenderMode

    @Environment(NavigationCoordinator.self) private var navigationCoordinator

    /// `onBookmarkChanged` is never called: every row reads bookmarks from
    /// `PostInteractionStore`. It stays until its callers stop passing it.
    init(
        post: P,
        timelineSharer: (any ActorProtocol)? = nil,
        timelineAdded: String? = nil,
        showAuthor: Bool = true,
        disableNavigation: Bool = false,
        enableSneakPeek: Bool = false,
        contentRenderMode: HTMLContentRenderMode = .richWebView,
        onBookmarkChanged _: ((String, Bool) -> Void)? = nil
    ) {
        self.post = post
        self.timelineSharer = timelineSharer
        self.timelineAdded = timelineAdded
        self.showAuthor = showAuthor
        self.disableNavigation = disableNavigation
        self.enableSneakPeek = enableSneakPeek && !disableNavigation
        self.contentRenderMode = contentRenderMode
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                if showAuthor, let booster {
                    RepostIndicator(
                        actor: booster,
                        enableSneakPeek: enableSneakPeek,
                        prefersPlainTextName: contentRenderMode == .lightweightText
                    )
                }

                if timelineSharer != nil {
                    card(for: post)
                } else if let original = post.sharedPost {
                    card(for: original)
                } else {
                    if showAuthor {
                        AuthorHeader(
                            actor: post.actor,
                            style: .feed,
                            prefersPlainTextName: contentRenderMode == .lightweightText,
                            enableSneakPeek: enableSneakPeek
                        )
                    }

                    if post.isArticle {
                        ArticleSummaryCard(post: post, onRead: openPost)
                    } else {
                        PostBodyContent(
                            post: post,
                            isEmbedded: false,
                            contentRenderMode: contentRenderMode,
                            disableNavigation: disableNavigation,
                            enableSneakPeek: enableSneakPeek
                        )
                    }
                }

                Text(DateFormatHelper.relativeTime(from: timelineAdded ?? post.published))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            PostEngagementBar(
                post: post,
                showsZeroCounts: false,
                allowsDeletion: timelineSharer == nil,
                onViewReplies: openThread
            )
            .id(PostEngagementBarIdentity(postID: post.id))
        }
    }

    private var booster: (any ActorProtocol)? {
        timelineSharer ?? (post.sharedPost == nil ? nil : post.actor)
    }

    private func card(for original: some PostProtocol) -> some View {
        EmbeddedPostCard(
            post: original,
            contentRenderMode: contentRenderMode,
            disableNavigation: disableNavigation,
            enableSneakPeek: enableSneakPeek
        )
    }

    private func openPost() {
        navigationCoordinator.navigateToPost(id: post.id)
    }

    private func openThread() {
        navigationCoordinator.navigateToPost(id: post.interactionID)
    }
}
