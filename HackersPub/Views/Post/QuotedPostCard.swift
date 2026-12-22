import SwiftUI

/// A quoted post. The card contains links and an author button of its own, so it
/// opens with a tap gesture, and with a named action for assistive technology.
struct QuotedPostCard<QuotedPost: QuotedPostProtocol>: View {
    let quotedPost: QuotedPost
    var contentRenderMode: HTMLContentRenderMode = .richWebView
    var disableNavigation = false
    var enableSneakPeek = false
    var showFullDateTime = false
    var relationships = ActorRelationshipCoordinator.shared

    @Environment(\.postInteractionStore) private var store
    /// Says so even if the app knows nothing else about the quoted post.
    @State private var deletedPostID: String?
    @Environment(NavigationCoordinator.self) private var navigationCoordinator
    @AppStorage(MarkdownMaxLengthPreference.key)
    private var markdownMaxLength = MarkdownMaxLengthPreference.defaultValue

    var body: some View {
        Group {
            if isUnavailable {
                UnavailablePostCard()
            } else {
                card
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .postContentDidChange)) { notification in
            if case let .postDeleted(postID)? = PostContentEventCenter.event(from: notification) {
                deletedPostID = postID == quotedPost.id ? postID : deletedPostID
            }
        }
    }

    private var isUnavailable: Bool {
        deletedPostID == quotedPost.id
            || PostRowVisibility(interactions: store, relationships: relationships)
            .isHidden(PostRowSubject(postIDs: [quotedPost.id], actorIDs: [quotedPost.actor.id]))
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            AuthorHeader(
                actor: quotedPost.actor,
                style: .quoted,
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
                preview
            }

            PostTimestamp(text: publishedText, visibility: quotedPost.visibility)
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .clipShape(.rect(cornerRadius: 8))
        .opensPost(isEnabled: !disableNavigation, cornerRadius: 8, action: openPost)
    }

    /// Cut like the post itself, because a quoted article can be very long.
    private var preview: some View {
        let content = PostPreviewContent.make(from: quotedPost.content, maxLength: markdownMaxLength)
        let open: (() -> Void)? = disableNavigation ? nil : { openPost() }

        return EmbeddedPostContentPreviewView(
            html: content.html,
            media: MediaItem.items(from: quotedPost.media),
            onTap: open,
            suppressLongPressInteractions: enableSneakPeek,
            sneakPeekPostId: enableSneakPeek ? quotedPost.id : nil,
            sneakPeekActorHandle: enableSneakPeek ? quotedPost.actor.handle : nil,
            readMoreText: content.readMoreText
        )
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
