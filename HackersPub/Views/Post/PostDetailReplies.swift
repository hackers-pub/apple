import SwiftUI

struct PostDetailReplies: View {
    let model: PostDetailModel

    var body: some View {
        let replies = model.visibleReplies

        if !replies.isEmpty || model.hasMoreReplies {
            Divider()
                .padding(.horizontal)

            LazyVStack(alignment: .leading, spacing: 12) {
                Text(PostL10n.repliesTitle)
                    .font(.headline)
                    .padding(.horizontal)

                ForEach(replies, id: \.id) { reply in
                    VStack(alignment: .leading, spacing: 12) {
                        PostView(post: reply)
                        if model.hasReplies(reply) {
                            ContinueThreadButton(postID: reply.interactionID)
                        }
                        Divider()
                    }
                    .padding(.horizontal)
                }

                if model.hasMoreReplies {
                    footer
                }
            }
        }
    }

    @ViewBuilder
    private var footer: some View {
        if model.isLoadingMoreReplies {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding()
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if let error = model.moreRepliesError {
                    Text(error.localizedDescription)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Button(action: loadMore) {
                    Text(model.moreRepliesError == nil ? PostL10n.loadMoreReplies : PostL10n.retry)
                        .minimumHitTarget()
                }
            }
            .padding(.horizontal)
        }
    }

    private func loadMore() {
        Task {
            await model.loadMoreReplies()
        }
    }
}
