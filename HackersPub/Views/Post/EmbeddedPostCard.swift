import SwiftUI

/// The original of a boost, inside a feed row.
struct EmbeddedPostCard<P: PostProtocol>: View {
    let post: P
    let interactions: PostInteractionEntry
    let contentRenderMode: HTMLContentRenderMode
    let disableNavigation: Bool
    let enableSneakPeek: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            AuthorHeader(
                actor: post.actor,
                style: .feed,
                enableSneakPeek: enableSneakPeek
            )

            PostBodyContent(
                post: post,
                interactions: interactions,
                isEmbedded: true,
                contentRenderMode: contentRenderMode,
                disableNavigation: disableNavigation,
                enableSneakPeek: enableSneakPeek
            )

            PostTimestamp(
                text: DateFormatHelper.relativeTime(from: post.published),
                visibility: post.visibility
            )
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .clipShape(.rect(cornerRadius: 8))
    }
}
