import SwiftUI

/// A quoted post. The card contains links and an author button of its own, so it
/// opens with a tap gesture, and with a named action for assistive technology.
struct QuotedPostCard<QuotedPost: QuotedPostProtocol>: View {
    let quotedPost: QuotedPost
    var contentRenderMode: HTMLContentRenderMode = .richWebView
    var disableNavigation = false
    var enableSneakPeek = false
    var showFullDateTime = false

    @Environment(NavigationCoordinator.self) private var navigationCoordinator

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            AuthorHeader(
                actor: quotedPost.actor,
                style: .quoted,
                prefersPlainTextName: contentRenderMode == .lightweightText,
                enableSneakPeek: enableSneakPeek
            )

            SensitiveContentGate(
                isSensitive: quotedPost.sensitive,
                summary: quotedPost.summary,
                kind: .post,
                contentID: quotedPost.id
            ) {
                if let name = quotedPost.name {
                    Text(name)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                }

                EmbeddedPostContentPreviewView(
                    html: quotedPost.content,
                    media: MediaItem.items(from: quotedPost.media),
                    onTap: disableNavigation ? nil : { openPost() },
                    suppressLongPressInteractions: enableSneakPeek,
                    sneakPeekPostId: enableSneakPeek ? quotedPost.id : nil,
                    sneakPeekActorHandle: enableSneakPeek ? quotedPost.actor.handle : nil
                )
            }

            Text(publishedText)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .clipShape(.rect(cornerRadius: 8))
        .opensPost(isEnabled: !disableNavigation, cornerRadius: 8, action: openPost)
    }

    private var publishedText: String {
        showFullDateTime
            ? DateFormatHelper.fullDateTime(from: quotedPost.published)
            : DateFormatHelper.relativeTime(from: quotedPost.published)
    }

    private func openPost() {
        navigationCoordinator.navigateToPost(id: quotedPost.id)
    }
}
