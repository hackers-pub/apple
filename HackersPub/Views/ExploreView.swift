import SwiftUI

enum ExploreScope: CaseIterable, Hashable {
    case local
    case global

    var displayName: String {
        switch self {
        case .local:
            NSLocalizedString("explore.scope.local", comment: "Local scope")
        case .global:
            NSLocalizedString("explore.scope.global", comment: "Global scope")
        }
    }
}

struct ExploreView: View {
    @Binding var showingComposeView: Bool
    @State private var selectedScope: ExploreScope = .local
    // Both scopes keep their rows and place while the other one is shown.
    @State private var localController = TimelineFeedController(source: .localTimeline())
    @State private var globalController = TimelineFeedController(source: .publicTimeline())
    @State private var showingSettings = false
    @State private var showingArticleEditor = false
    @State private var showingArticleDrafts = false
    @Environment(NavigationCoordinator.self) private var navigationCoordinator
    @Environment(AuthManager.self) private var authManager

    init(showingComposeView: Binding<Bool> = .constant(false)) {
        _showingComposeView = showingComposeView
    }

    var body: some View {
        NavigationStack(path: navigationCoordinator.pathBinding(for: .explore)) {
            Group {
                switch selectedScope {
                case .local:
                    TimelineFeedView(
                        controller: localController,
                        emptyText: .explore,
                        edgeID: \.timelineListID,
                        post: \.node.fragments.postFields,
                        sharer: { $0.lastSharer?.fragments.actorFields },
                        added: \.added
                    )
                case .global:
                    TimelineFeedView(
                        controller: globalController,
                        emptyText: .explore,
                        edgeID: \.timelineListID,
                        post: \.node.fragments.postFields,
                        sharer: { $0.lastSharer?.fragments.actorFields },
                        added: \.added
                    )
                }
            }
            .navigationTitle(NSLocalizedString("nav.explore", comment: "Explore navigation title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                NotificationsCompanionToolbarItem()

                ToolbarItemGroup(placement: .topBarLeading) {
                    ViewerProfileButton()

                    Button {
                        showingSettings = true
                    } label: {
                        Label(NSLocalizedString("common.settings", comment: "Settings button"), systemImage: "gear")
                    }
                }

                ToolbarItem(placement: .principal) {
                    Picker(NSLocalizedString("explore.scope", comment: "Scope picker"), selection: $selectedScope) {
                        ForEach(ExploreScope.allCases, id: \.self) { scope in
                            Text(scope.displayName).tag(scope)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                if authManager.isAuthenticated {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button {
                                showingComposeView = true
                            } label: {
                                Label(
                                    NSLocalizedString("common.newPost", comment: "New note button"),
                                    systemImage: "square.and.pencil"
                                )
                            }
                            Button {
                                showingArticleEditor = true
                            } label: {
                                Label(
                                    NSLocalizedString("article.new", comment: "New article"),
                                    systemImage: "doc.badge.plus"
                                )
                            }
                            Button {
                                showingArticleDrafts = true
                            } label: {
                                Label(
                                    NSLocalizedString("article.drafts", comment: "Article drafts"),
                                    systemImage: "tray.full"
                                )
                            }
                        } label: {
                            Label(NSLocalizedString("common.compose", comment: "Compose menu"), systemImage: "plus")
                        }
                    }
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
            .sheet(isPresented: $showingArticleEditor) {
                ArticleEditorView {
                    showingArticleEditor = false
                }
            }
            .sheet(isPresented: $showingArticleDrafts) {
                ArticleDraftListView()
            }
            .appNavigationDestinations()
        }
        .onReceive(NotificationCenter.default.publisher(for: .postContentDidChange)) { notification in
            localController.handlePostContentNotification(notification)
            globalController.handlePostContentNotification(notification)
        }
    }
}
