import SwiftUI

/// Author, text, quoted post and date of a post that is not a boost.
struct PostDetailBody: View {
    let model: PostDetailModel
    let post: HackersPub.PostFields
    let scrollProxy: ScrollViewProxy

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
                }
            }

            if let quotedPost = post.quotedPost {
                QuotedPostCard(quotedPost: quotedPost, showFullDateTime: true)
            }

            HStack {
                Text(DateFormatHelper.fullDateTime(from: post.published))
                    .font(.caption)
                Text("•")
                Image(systemName: post.visibility.systemImage)
                    .font(.caption)
            }
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal)
    }

    private func reload() {
        Task {
            await model.load()
        }
    }
}

private extension PostVisibilityKind {
    var systemImage: String {
        switch self {
        case .public: "globe"
        case .unlisted: "lock.open"
        case .followers: "person.2"
        case .direct: "envelope"
        case .none, .unknown: "questionmark"
        }
    }
}
