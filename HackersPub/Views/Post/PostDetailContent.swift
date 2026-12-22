import SwiftUI

/// Everything a detail screen shows once its post has loaded.
struct PostDetailContent: View {
    private enum ScrollAnchor: Hashable {
        case replies
    }

    let model: PostDetailModel
    let post: HackersPub.PostFields
    let scrollProxy: ScrollViewProxy
    /// The height that the thread can fill without scrolling.
    let visibleHeight: CGFloat
    let anchor: PostThreadAnchor

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.postInteractionStore) private var store

    var body: some View {
        let ancestors = model.ancestors

        VStack(alignment: .leading, spacing: 0) {
            if let parent = model.parent {
                PostThreadTop(model: model)
                    .id(parent.id)
            }

            ForEach(ancestors, id: \.id) { ancestor in
                PostDetailParent(parent: ancestor, isUnavailable: model.isUnavailable(ancestor))
                    .padding(.top)
                    .threadItem(.ancestor(ancestor.id), anchor: anchor)
            }

            thread
                // Room to keep a short thread where it is once posts are above it.
                .frame(minHeight: ancestors.isEmpty ? nil : visibleHeight, alignment: .top)
                .threadItem(.post(post.id), anchor: anchor)
        }
        .readableFeedWidth()
    }

    private var thread: some View {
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

                PostDetailCard(post: original, interactions: store.entry(showing: post), showsQuotedPost: true)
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
