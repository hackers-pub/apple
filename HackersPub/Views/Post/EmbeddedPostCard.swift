import SwiftUI

/// The original of a boost, inside a feed row.
struct EmbeddedPostCard<P: PostProtocol>: View {
    let post: P
    let contentRenderMode: HTMLContentRenderMode
    let disableNavigation: Bool
    let enableSneakPeek: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            AuthorHeader(
                actor: post.actor,
                style: .feed,
                prefersPlainTextName: contentRenderMode == .lightweightText,
                enableSneakPeek: enableSneakPeek
            )

            PostBodyContent(
                post: post,
                isEmbedded: true,
                contentRenderMode: contentRenderMode,
                disableNavigation: disableNavigation,
                enableSneakPeek: enableSneakPeek
            )

            Text(DateFormatHelper.relativeTime(from: post.published))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .clipShape(.rect(cornerRadius: 8))
    }
}
