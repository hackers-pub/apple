import SwiftUI

/// Everything a detail screen shows once its post has loaded.
struct PostDetailContent: View {
    private enum ScrollAnchor: Hashable {
        case replies
    }

    let model: PostDetailModel
    let post: HackersPub.PostFields
    let scrollProxy: ScrollViewProxy

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let parent = model.parent {
                PostDetailParent(parent: parent, isUnavailable: model.isUnavailable(parent))
            }

            if let original = post.sharedPost {
                AuthorHeader(actor: post.actor, style: .detail)
                    .padding(.horizontal)

                Text(PostL10n.reposted)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)

                PostDetailCard(post: original, showsQuotedPost: true)
                    .padding(.horizontal)
            } else {
                PostDetailBody(model: model, post: post, scrollProxy: scrollProxy)
            }

            Divider()
                .padding(.horizontal)

            PostEngagementBar(
                post: post,
                showsZeroCounts: true,
                onViewReplies: viewReplies,
                onQuoteComposerDismissed: reload
            )
            .id(PostEngagementBarIdentity(postID: post.id))
            .padding(.horizontal)

            Color.clear
                .frame(height: 0)
                .id(ScrollAnchor.replies)

            PostDetailReplies(model: model)
        }
        .padding(.vertical)
        .readableFeedWidth()
    }

    private func reload() {
        Task {
            await model.load()
        }
    }

    private func viewReplies() {
        scrollToReplies()
        Task {
            await model.loadRepliesIfMissing()
            scrollToReplies()
        }
    }

    private func scrollToReplies() {
        withAnimation(reduceMotion ? nil : .easeInOut) {
            scrollProxy.scrollTo(ScrollAnchor.replies, anchor: .top)
        }
    }
}
