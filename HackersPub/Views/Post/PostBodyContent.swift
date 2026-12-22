import SwiftUI

/// Title, text, media and quoted post of a feed row. It adds no container, so its
/// parts take the spacing of the stack around them.
struct PostBodyContent<P: PostProtocol>: View {
    let post: P
    /// Whether the post is shown in a card, as the original of a boost is.
    let isEmbedded: Bool
    let contentRenderMode: HTMLContentRenderMode
    let disableNavigation: Bool
    let enableSneakPeek: Bool

    @Environment(NavigationCoordinator.self) private var navigationCoordinator
    @AppStorage(MarkdownMaxLengthPreference.key)
    private var markdownMaxLength = MarkdownMaxLengthPreference.defaultValue

    var body: some View {
        let content = PostPreviewContent.make(from: post.content, maxLength: markdownMaxLength)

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

            if isEmbedded {
                EmbeddedPostContentPreviewView(
                    html: content.html,
                    media: MediaItem.items(from: post.media),
                    onTap: disableNavigation ? nil : { openPost() },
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
                    onTap: disableNavigation ? nil : { openPost() },
                    suppressLongPressInteractions: enableSneakPeek,
                    sneakPeekPostId: enableSneakPeek ? post.id : nil,
                    sneakPeekActorHandle: enableSneakPeek ? post.actor.handle : nil,
                    sneakPeekShareURL: post.resolvedShareURL,
                    readMoreText: content.readMoreText
                )
            }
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

    private func openPost() {
        navigationCoordinator.navigateToPost(id: post.id)
    }
}
