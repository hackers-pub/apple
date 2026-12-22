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

    init(showingComposeView: Binding<Bool> = .constant(false)) {
        _showingComposeView = showingComposeView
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
                showingArticleDrafts: $showingArticleDrafts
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
        .appNavigationDestinations()
        .onReceive(NotificationCenter.default.publisher(for: .postContentDidChange)) { notification in
            for controller in controllers.values {
                controller.handlePostContentNotification(notification)
            }
        }
    }
}
