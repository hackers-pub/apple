import SwiftUI

/// Author, text, poll, quoted post and date of a post that is not a boost.
struct PostDetailBody: View {
    let model: PostDetailModel
    let post: HackersPub.PostFields
    let scrollProxy: ScrollViewProxy

    @Environment(\.postInteractionStore) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            AuthorHeader(actor: post.actor, style: .detail)

            if post.isArticle {
                PostDetailArticle(
                    post: post,
                    article: model.article,
                    scrollProxy: scrollProxy,
                    onEdited: reload
                )
            } else {
                SensitiveContentGate(
                    isSensitive: post.sensitive,
                    summary: post.summary,
                    kind: .post,
                    contentID: post.id
                ) {
                    if let title = post.name {
                        Text(title)
                            .font(.title2)
                            .bold()
                    }
                    PostContentDetailView(html: post.content, media: MediaItem.items(from: post.media))
                    PollView(entry: store.entry(showing: post), authorHandle: post.actor.handle)
                }
            }

            if let quotedPost = post.quotedPost {
                QuotedPostCard(quotedPost: quotedPost, showFullDateTime: true)
            }

            PostTimestamp(
                text: DateFormatHelper.fullDateTime(from: post.published),
                visibility: post.visibility,
                showsEveryVisibility: true
            )
        }
        .padding(.horizontal)
    }

    private func reload() {
        Task {
            await model.load()
        }
    }
}
