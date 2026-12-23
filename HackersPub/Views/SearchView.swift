import SwiftUI

enum SearchResultType: Identifiable, Hashable {
    case post(HackersPub.PostFields)
    case actor(SearchActor)
    case resolvedPost(id: String, url: String)

    var id: String {
        switch self {
        case let .post(post): return "post-\(post.id)"
        case let .actor(actor): return "actor-\(actor.id)"
        case let .resolvedPost(id, _): return "resolved-post-\(id)"
        }
    }
}

enum SearchResultNavigationOwner: Equatable {
    case actorRow
    case postView
    case resolvedPostRow
}

struct SearchResultNavigationPlan: Equatable {
    let owner: SearchResultNavigationOwner
    let destination: NavigationDestination
}

extension SearchResultType {
    var navigationPlan: SearchResultNavigationPlan {
        switch self {
        case let .actor(actor):
            SearchResultNavigationPlan(
                owner: .actorRow,
                destination: .profile(handle: actor.handle)
            )
        case let .post(post):
            SearchResultNavigationPlan(
                owner: .postView,
                destination: .post(id: post.sharedPost?.id ?? post.id)
            )
        case let .resolvedPost(id, _):
            SearchResultNavigationPlan(
                owner: .resolvedPostRow,
                destination: .post(id: id)
            )
        }
    }

    var postID: String? {
        switch self {
        case let .post(post): post.id
        case let .resolvedPost(id, _): id
        case .actor: nil
        }
    }

    var postRowSubject: PostRowSubject {
        switch self {
        case let .post(post): PostRowSubject(post: post)
        case let .resolvedPost(id, _): PostRowSubject(postIDs: [id], interactionID: id)
        case .actor: PostRowSubject()
        }
    }
}

typealias SearchRouterRequestAcknowledgement = @MainActor (SearchRequest) -> Void

struct SearchView: View {
    @Binding var searchText: String
    @Binding var showingComposeView: Bool
    let searchSubmitRequest: SearchSubmitRequest?
    let routerSearchRequest: SearchRequest?
    let onRouterSearchRequestHandled: SearchRouterRequestAcknowledgement
    @State private var searchSession: SearchSession
    @State private var visibility = PostRowVisibility()
    @State private var recentSearchStore: SearchRecentStore
    @State private var routerRequestCoordinator = SearchRouterRequestCoordinator()
    @Environment(NavigationCoordinator.self) private var navigationCoordinator
    @Environment(AuthManager.self) private var authManager

    /// Guests cannot search accounts.
    private var initialDescription: String {
        authManager.isAuthenticated
            ? NSLocalizedString("search.initial.description", comment: "Initial search description")
            : NSLocalizedString("search.initial.guestDescription", comment: "Initial search description for guests")
    }

    var body: some View {
        NavigationStack(path: navigationCoordinator.pathBinding(for: .search)) {
            Group {
                if searchText.isEmpty {
                    if recentSearchStore.searches.isEmpty {
                        ContentUnavailableView(
                            NSLocalizedString("nav.search", comment: "Search navigation title"),
                            systemImage: "magnifyingglass",
                            description: Text(initialDescription)
                        )
                        .accessibilityIdentifier("search.initial")
                    } else {
                        SearchRecentList(store: recentSearchStore, select: selectRecent)
                    }
                } else if let errorMessage = searchSession.failureMessage, searchSession.results.isEmpty {
                    LoadFailureView(message: errorMessage, retry: searchSession.retry)
                } else {
                    SearchResultsList(session: searchSession, visibility: visibility)
                }
            }
            .navigationTitle(NSLocalizedString("nav.search", comment: "Search navigation title"))
            .appNavigationDestinations()
            .toolbar {
                NotificationsCompanionToolbarItem()

                if authManager.isAuthenticated {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            showingComposeView = true
                        } label: {
                            Label(
                                NSLocalizedString("common.newPost", comment: "New post button"),
                                systemImage: "square.and.pencil"
                            )
                        }
                    }
                }
            }
            .onChange(of: authManager.accountIdentity?.id, initial: true) { _, accountID in
                recentSearchStore.showSearches(ofAccount: accountID, isSignedIn: authManager.isAuthenticated)
            }
            .onChange(of: authManager.isAuthenticated) { _, isSignedIn in
                recentSearchStore.showSearches(ofAccount: authManager.accountIdentity?.id, isSignedIn: isSignedIn)
            }
            .onChange(of: searchText) { _, newValue in
                handleSearchTextChange(newValue)
            }
            .onChange(of: searchSubmitRequest) { _, submitRequest in
                guard let submitRequest else { return }
                searchSession.submit(submitRequest.query)
            }
            .task(id: routerSearchRequest?.id) {
                handleRouterSearchRequest(routerSearchRequest)
            }
            .onAppear {
                searchSession.viewDidAppear(query: searchText)
            }
            .onDisappear {
                searchSession.viewDidDisappear()
            }
            .onReceive(NotificationCenter.default.publisher(for: .postContentDidChange)) { notification in
                visibility.handlePostContentNotification(notification)
            }
        }
        .accessibilityIdentifier("search.screen")
    }
}

extension SearchView {
    init(
        searchText: Binding<String>,
        showingComposeView: Binding<Bool> = .constant(false),
        searchSubmitRequest: SearchSubmitRequest? = nil,
        routerSearchRequest: SearchRequest? = nil,
        onRouterSearchRequestHandled: @escaping SearchRouterRequestAcknowledgement = { _ in }
    ) {
        _searchText = searchText
        _showingComposeView = showingComposeView
        self.searchSubmitRequest = searchSubmitRequest
        self.routerSearchRequest = routerSearchRequest
        self.onRouterSearchRequestHandled = onRouterSearchRequestHandled
        let recentSearchStore = SearchRecentStore()
        _recentSearchStore = State(initialValue: recentSearchStore)
        _searchSession = State(initialValue: SearchSession(
            request: { try await SearchService().search(query: $0) },
            morePosts: { try await SearchService().morePosts(query: $0, after: $1) },
            onSuccessfulExplicitSearch: { query in
                recentSearchStore.record(query)
            }
        ))
    }
}

private extension SearchView {
    func selectRecent(_ query: String) {
        searchText = query
        searchSession.selectRecent(query)
    }

    func handleSearchTextChange(_ newValue: String) {
        routerRequestCoordinator.handleAutomaticInput(
            newValue,
            currentQuery: searchText,
            submit: searchSession.inputChanged
        )
    }

    func handleRouterSearchRequest(_ request: SearchRequest?) {
        guard routerRequestCoordinator.handle(
            request,
            currentQuery: searchText,
            applyQuery: { searchText = $0 },
            submit: searchSession.submit
        ), let request else {
            return
        }
        onRouterSearchRequestHandled(request)
    }
}
