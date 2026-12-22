import SwiftUI

struct BookmarksView: View {
    @Binding var showingComposeView: Bool
    @State private var selectedFilter: BookmarkFilter = .all
    // Each filter keeps its rows and place while another one is shown.
    @State private var controllers = Dictionary(
        uniqueKeysWithValues: BookmarkFilter.allCases.map { filter in
            (filter, TimelineFeedController(source: .bookmarks(filter)))
        }
    )
    @State private var showingSettings = false
    @State private var showingArticleEditor = false
    @State private var showingArticleDrafts = false

    /// A pushed screen has a back button where the account would be.
    private let isPushed: Bool

    init(showingComposeView: Binding<Bool>, isPushed: Bool = false) {
        _showingComposeView = showingComposeView
        self.isPushed = isPushed
    }

    var body: some View {
        Group {
            if let controller = controllers[selectedFilter] {
                TimelineFeedView(
                    controller: controller,
                    emptyText: .bookmarks,
                    edgeID: \.node.id,
                    post: \.node.fragments.postFields,
                    followsNewPosts: false
                )
                .id(selectedFilter)
            }
        }
        .navigationTitle(NSLocalizedString("bookmarks.title", comment: "Bookmarks navigation title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            NotificationsCompanionToolbarItem()

            BookmarkNavigationToolbar(
                showingComposeView: $showingComposeView,
                selectedFilter: $selectedFilter,
                showingSettings: $showingSettings,
                showingArticleEditor: $showingArticleEditor,
                showingArticleDrafts: $showingArticleDrafts,
                showsAccount: !isPushed
            )
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showingArticleEditor) {
            ArticleEditorView {
                showingArticleEditor = false
                controllers[selectedFilter]?.requestRefresh()
            }
        }
        .sheet(isPresented: $showingArticleDrafts) {
            ArticleDraftListView()
        }
        .onReceive(NotificationCenter.default.publisher(for: .postContentDidChange)) { notification in
            for controller in controllers.values {
                controller.handlePostContentNotification(notification)
            }
        }
    }
}

/// Bookmarks opened from the viewer's profile. A phone has no room for a sixth tab, and posts do not
/// open from a tab that the system moves behind More.
struct PushedBookmarksView: View {
    @State private var showingComposeView = false

    var body: some View {
        BookmarksView(showingComposeView: $showingComposeView, isPushed: true)
            .toolbarVisibility(.hidden, for: .tabBar)
            .sheet(isPresented: $showingComposeView) {
                ComposeView()
            }
    }
}
