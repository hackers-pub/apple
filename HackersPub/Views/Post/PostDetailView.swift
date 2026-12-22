import SwiftUI

struct PostDetailView: View {
    let postId: String

    @Environment(\.dismiss) private var dismiss
    @State private var model = PostDetailModel()

    /// `onBookmarkChanged` is never called: every screen reads bookmarks from
    /// `PostInteractionStore`. It stays until its callers stop passing it.
    init(postId: String, onBookmarkChanged _: ((String, Bool) -> Void)? = nil) {
        self.postId = postId
    }

    var body: some View {
        ScrollViewReader { scrollProxy in
            ScrollView {
                // The model learns about a new destination only after this view
                // was drawn, so check that its content is for this one.
                if model.destinationID == postId, let post = model.post {
                    PostDetailContent(model: model, post: post, scrollProxy: scrollProxy)
                } else if model.destinationID == postId, let error = model.loadError {
                    PostDetailFailure(message: error.localizedDescription)
                } else {
                    ProgressView()
                        .padding()
                }
            }
        }
        .navigationTitle(PostL10n.postTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.hidden, for: .tabBar)
        .task(id: postId) {
            await model.show(postId)
        }
        .refreshable {
            await model.load()
        }
        .onReceive(NotificationCenter.default.publisher(for: .postContentDidChange), perform: handle)
        .onChange(of: model.isPostDeleted) { _, isDeleted in
            if isDeleted {
                dismiss()
            }
        }
        .onChange(of: model.deletedReplyCount) { oldCount, newCount in
            if newCount > oldCount {
                Task {
                    await model.refreshCounts()
                }
            }
        }
        .alert(
            NSLocalizedString("post.refresh.error.title", comment: "Post refresh error title"),
            isPresented: $model.isShowingRefreshError,
            presenting: model.refreshError
        ) { _ in
            Button(PostL10n.retry) {
                Task {
                    await model.load()
                }
            }
            Button(PostL10n.cancel, role: .cancel) {}
        } message: { error in
            Text(error.localizedDescription)
        }
    }

    private func handle(_ notification: Notification) {
        guard let event = PostContentEventCenter.event(from: notification) else { return }
        Task {
            await model.handle(event)
        }
    }
}
