import SwiftUI

struct PostDetailView: View {
    let postId: String

    @Environment(\.dismiss) private var dismiss
    @State private var model: PostDetailModel
    @State private var anchor = PostThreadAnchor()
    @State private var visibleHeight: CGFloat = 0

    init(postId: String, model: PostDetailModel? = nil) {
        self.postId = postId
        _model = State(initialValue: model ?? PostDetailModel())
    }

    var body: some View {
        ScrollViewReader { scrollProxy in
            ScrollView {
                // The model learns about a new destination only after this view
                // was drawn, so check that its content is for this one.
                if model.destinationID == postId, let post = model.post {
                    PostDetailContent(
                        model: model,
                        post: post,
                        scrollProxy: scrollProxy,
                        visibleHeight: visibleHeight,
                        anchor: anchor
                    )
                } else if model.destinationID == postId, let error = model.loadError {
                    PostLoadFailure(message: error.localizedDescription, retry: reload)
                } else {
                    ProgressView()
                        .padding()
                }
            }
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.containerSize.height
            } action: { _, height in
                visibleHeight = height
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
            NSLocalizedString("post.refresh.failed.title", comment: "Post refresh error title"),
            isPresented: $model.isShowingRefreshError,
            presenting: model.refreshError
        ) { _ in
            Button(PostL10n.retry, action: reload)
            Button(PostL10n.cancel, role: .cancel) {}
        } message: { error in
            Text(error.localizedDescription)
        }
    }

    private func reload() {
        Task {
            await model.load()
        }
    }

    private func handle(_ notification: Notification) {
        guard let event = PostContentEventCenter.event(from: notification) else { return }
        Task {
            await model.handle(event)
        }
    }
}
