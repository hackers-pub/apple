import SwiftUI

struct NewsStoryDetailView: View {
    @State private var detail: NewsStoryDetailController
    @State private var noteDraft: NewsNoteDraft?

    @Environment(AuthManager.self) private var authManager
    @Environment(ExternalURLRouter.self) private var externalURLRouter

    init(storyId: String) {
        _detail = State(initialValue: NewsStoryDetailController(storyID: storyId))
    }

    private var loader: PagedLoader<String> {
        detail.discussion.loader
    }

    var body: some View {
        Group {
            if let story = detail.story {
                discussion(of: story)
            } else if case let .failed(.first, error) = loader.phase {
                LoadFailureView(message: error.localizedDescription, retry: loader.retry)
            } else if detail.isNotFound {
                ContentUnavailableView(
                    NSLocalizedString("news.detail.notFound.title", comment: "News story not found title"),
                    systemImage: "newspaper",
                    description: Text(NSLocalizedString("news.detail.notFound.description", comment: "News story not found description"))
                )
            } else {
                ProgressView(NSLocalizedString("timeline.loading", comment: "Loading indicator"))
            }
        }
        .navigationTitle(NSLocalizedString("nav.news", comment: "News navigation title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let story = detail.story {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if authManager.isAuthenticated {
                        Button(
                            NSLocalizedString("news.composeLink", comment: "Write a note with the news link"),
                            systemImage: "square.and.pencil"
                        ) {
                            noteDraft = NewsNoteDraft(link: story.url)
                        }
                    }

                    Button(NSLocalizedString("news.openLink", comment: "Open news link"), systemImage: "safari") {
                        openLink(story.url)
                    }
                }
            }
        }
        .sheet(item: $noteDraft) { draft in
            ComposeView(initialContent: draft.content)
        }
        .task {
            await detail.discussion.loadIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: .postContentDidChange)) { notification in
            detail.visibility.handlePostContentNotification(notification)
        }
    }

    private func discussion(of story: NewsStoryDetail) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if let error = loader.refreshError {
                    RefreshErrorBanner(error: error, retry: refresh)
                }

                NewsStoryHeaderView(story: story)
                    .padding()

                let posts = detail.visiblePosts
                if posts.isEmpty, loader.phase == .exhausted {
                    ContentUnavailableView(
                        NSLocalizedString("news.discussion.empty.title", comment: "No news discussion title"),
                        systemImage: "bubble.left.and.bubble.right",
                        description: Text(NSLocalizedString("news.discussion.empty.description", comment: "No news discussion description"))
                    )
                    .padding(.vertical, 32)
                } else {
                    PostRowsView(posts: posts, loader: loader)
                }
            }
            .readableFeedWidth()
        }
        .refreshable {
            await detail.discussion.refresh()
        }
    }

    private func refresh() {
        Task {
            await detail.discussion.refresh()
        }
    }

    private func openLink(_ value: String) {
        guard let url = NewsExternalURLPolicy.allowedURL(from: value) else { return }
        externalURLRouter.open(url)
    }
}
