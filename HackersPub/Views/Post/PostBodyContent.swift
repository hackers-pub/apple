import SwiftUI

/// Title, text, media, poll and quoted post of a feed row. The quoted post has a
/// warning of its own.
struct PostBodyContent<P: PostProtocol>: View {
    let post: P
    let interactions: PostInteractionEntry
    /// Whether the post is shown in a card, as the original of a boost is.
    let isEmbedded: Bool
    let contentRenderMode: HTMLContentRenderMode
    let disableNavigation: Bool
    let enableSneakPeek: Bool

    @Environment(NavigationCoordinator.self) private var navigationCoordinator
    @AppStorage(MarkdownMaxLengthPreference.key)
    private var markdownMaxLength = MarkdownMaxLengthPreference.defaultValue

    var body: some View {
        SensitiveContentGate(
            isSensitive: post.sensitive,
            summary: post.summary,
            kind: .post,
            contentID: post.id
        ) {
            if let name = post.name {
                Text(name)
                    .font(.headline)
            }
            preview
            PollView(entry: interactions, authorHandle: post.actor.handle)
        }

        if let quotedPost = post.quotedPost {
            QuotedPostCard(
                quotedPost: quotedPost,
                contentRenderMode: contentRenderMode,
                disableNavigation: disableNavigation,
                enableSneakPeek: enableSneakPeek
            )
        }
    }

    @ViewBuilder
    private var preview: some View {
        let content = PostPreviewContent.make(from: post.content, maxLength: markdownMaxLength)
        let open: (() -> Void)? = disableNavigation ? nil : { openPost() }

        if isEmbedded {
            EmbeddedPostContentPreviewView(
                html: content.html,
                media: MediaItem.items(from: post.media),
                onTap: open,
                suppressLongPressInteractions: enableSneakPeek,
                sneakPeekPostId: enableSneakPeek ? post.id : nil,
                sneakPeekActorHandle: enableSneakPeek ? post.actor.handle : nil,
                sneakPeekShareURL: post.resolvedShareURL,
                readMoreText: content.readMoreText
            )
        } else {
            PostContentPreviewView(
                html: content.html,
                media: MediaItem.items(from: post.media),
                onTap: open,
                suppressLongPressInteractions: enableSneakPeek,
                sneakPeekPostId: enableSneakPeek ? post.id : nil,
                sneakPeekActorHandle: enableSneakPeek ? post.actor.handle : nil,
                sneakPeekShareURL: post.resolvedShareURL,
                readMoreText: content.readMoreText
            )
        }
    }

    private func openPost() {
        navigationCoordinator.navigateToPost(id: post.id)
    }
}
