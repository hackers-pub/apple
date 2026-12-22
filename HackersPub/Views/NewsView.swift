import SwiftUI

struct NewsView: View {
    @State private var feed = NewsFeedController()
    @State private var showingSettings = false
    @State private var showingAdmin = false
    @State private var noteDraft: NewsNoteDraft?

    @Environment(AuthManager.self) private var authManager
    @Environment(NavigationCoordinator.self) private var navigationCoordinator

    var body: some View {
        NavigationStack(path: navigationCoordinator.pathBinding(for: .news)) {
            NewsStoryList(
                feed: feed,
                writeNote: authManager.isAuthenticated ? { noteDraft = NewsNoteDraft(link: $0) } : nil
            )
            .navigationTitle(NSLocalizedString("nav.news", comment: "News navigation title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                AccountToolbar(showingSettings: $showingSettings)
                NotificationsCompanionToolbarItem()

                if NewsToolbarPolicy.showsAdmin(
                    isAuthenticated: authManager.isAuthenticated,
                    isModerator: feed.moderation.isModerator
                ) {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(
                            NSLocalizedString("news.admin.title", comment: "News admin button"),
                            systemImage: "shield",
                            action: showAdmin
                        )
                    }
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
            .sheet(isPresented: $showingAdmin) {
                NewsAdminView(onDidUpdate: refreshStories)
            }
            .sheet(item: $noteDraft) { draft in
                ComposeView(initialContent: draft.content)
            }
            .appNavigationDestinations()
            .task(id: feed.selectedSort) {
                await feed.stories.loadIfNeeded()
            }
            .alert(
                NSLocalizedString("news.moderation.error.title", comment: "News moderation error title"),
                isPresented: isModerationFailurePresented,
                presenting: feed.moderation.error
            ) { failure in
                if failure.canRetry {
                    Button(NSLocalizedString("common.retry", comment: "Retry button"), action: retryModeration)
                }
                Button(NSLocalizedString("compose.error.ok", comment: "OK button"), role: .cancel) {}
            } message: { failure in
                Text(failure.message)
            }
        }
    }

    private var isModerationFailurePresented: Binding<Bool> {
        Binding(
            get: { feed.moderation.error != nil },
            set: { isPresented in
                if !isPresented {
                    feed.moderation.clearError()
                }
            }
        )
    }

    private func showAdmin() {
        showingAdmin = true
    }

    private func retryModeration() {
        Task {
            await feed.retryPenalty()
        }
    }

    private func refreshStories() {
        Task {
            await feed.stories.refresh()
        }
    }
}
