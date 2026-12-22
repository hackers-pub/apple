import SwiftUI

/// A related post in full: the parent of a reply, or the original of a boost.
struct PostDetailCard<P: PostProtocol>: View {
    let post: P
    let interactions: PostInteractionEntry
    let showsQuotedPost: Bool

    @Environment(NavigationCoordinator.self) private var navigationCoordinator

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            AuthorHeader(actor: post.actor, style: .detailCard)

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
                EmbeddedPostContentPreviewView(
                    html: post.content,
                    media: MediaItem.items(from: post.media)
                )
                PollView(entry: interactions, authorHandle: post.actor.handle)
            }

            if showsQuotedPost, let quotedPost = post.quotedPost {
                QuotedPostCard(quotedPost: quotedPost, showFullDateTime: true)
            }

            PostTimestamp(
                text: DateFormatHelper.fullDateTime(from: post.published),
                visibility: post.visibility
            )
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .clipShape(.rect(cornerRadius: 12))
        .opensPost(cornerRadius: 12, action: openPost)
    }

    private func openPost() {
        navigationCoordinator.navigateToPost(id: post.id)
    }
}
