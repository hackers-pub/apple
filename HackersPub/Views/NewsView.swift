import Apollo
import Kingfisher
import SwiftUI

enum NewsSortOption: String, CaseIterable, Identifiable {
    case popular
    case newest
    case allTime

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .popular:
            return NSLocalizedString("news.sort.popular", comment: "Popular news sort")
        case .newest:
            return NSLocalizedString("news.sort.newest", comment: "Newest news sort")
        case .allTime:
            return NSLocalizedString("news.sort.allTime", comment: "All-time news sort")
        }
    }

    var order: GraphQLEnum<HackersPub.NewsOrder> {
        switch self {
        case .popular:
            return .case(.popular)
        case .newest:
            return .case(.newest)
        case .allTime:
            return .case(.allTime)
        }
    }
}

enum NewsRequestKind: Equatable {
    case refresh
    case loadMore
}

func isNewsRequestCancellation(_ error: Error) -> Bool {
    if error is CancellationError {
        return true
    }

    guard let urlError = error as? URLError else { return false }
    return urlError.code == .cancelled
}

func newsGraphQLErrorMessage(for graphQLError: GraphQLError) -> String {
    graphQLError.message?.nilIfBlank ?? graphQLError.localizedDescription
}

enum NewsExternalURLPolicy {
    static func allowedURL(from value: String) -> URL? {
        guard let url = URL(string: value),
              HTMLWebNavigationPolicy.isAllowedUserURL(url)
        else {
            return nil
        }
        return url
    }
}

struct NewsFeedRequestToken<Sort: Equatable>: Equatable {
    let requestID: Int
    let kind: NewsRequestKind
    let requestedSort: Sort
    let cursor: String?
}

struct NewsFeedState<Sort: Equatable, Edge> {
    var selectedSort: Sort
    private(set) var loadedSort: Sort?
    private(set) var edges: [Edge] = []
    private(set) var hasNextPage = false
    private(set) var endCursor: String?
    private(set) var requestLifecycle = NewsRequestLifecycle()
    private(set) var failedRequestKind: NewsRequestKind?

    init(selectedSort: Sort) {
        self.selectedSort = selectedSort
    }

    var isLoading: Bool {
        requestLifecycle.isLoading
    }

    var errorMessage: String? {
        requestLifecycle.errorMessage
    }

    var shouldLoadInitial: Bool {
        loadedSort == nil && !isLoading
    }

    var canLoadMore: Bool {
        hasNextPage && endCursor != nil && !isLoading && loadedSort == selectedSort
    }

    var retryRequestKind: NewsRequestKind {
        failedRequestKind == .loadMore ? .loadMore : .refresh
    }

    mutating func resetForSortChange() {
        edges = []
        endCursor = nil
        hasNextPage = false
        loadedSort = nil
        failedRequestKind = nil
        if !requestLifecycle.isLoading {
            requestLifecycle.finish(requestID: requestLifecycle.currentRequestID, outcome: .cancelled)
        }
    }

    @discardableResult
    mutating func beginRefresh() -> NewsFeedRequestToken<Sort> {
        let requestID = requestLifecycle.begin()
        failedRequestKind = nil
        return NewsFeedRequestToken(
            requestID: requestID,
            kind: .refresh,
            requestedSort: selectedSort,
            cursor: nil
        )
    }

    mutating func beginLoadMore() -> NewsFeedRequestToken<Sort>? {
        guard canLoadMore, let endCursor else { return nil }
        let requestID = requestLifecycle.begin()
        failedRequestKind = nil
        return NewsFeedRequestToken(
            requestID: requestID,
            kind: .loadMore,
            requestedSort: selectedSort,
            cursor: endCursor
        )
    }

    func shouldAccept(_ token: NewsFeedRequestToken<Sort>, taskCancelled: Bool) -> Bool {
        guard requestLifecycle.isCurrent(token.requestID), !taskCancelled else {
            return false
        }
        guard token.requestedSort == selectedSort else {
            return false
        }
        if token.kind == .loadMore {
            return loadedSort == token.requestedSort
        }
        return true
    }

    @discardableResult
    mutating func applyRefreshSuccess(
        _ token: NewsFeedRequestToken<Sort>,
        edges: [Edge],
        hasNextPage: Bool,
        endCursor: String?,
        taskCancelled: Bool = false
    ) -> Bool {
        guard token.kind == .refresh, shouldAccept(token, taskCancelled: taskCancelled) else {
            finishCancelled(token)
            return false
        }

        self.edges = edges
        self.hasNextPage = hasNextPage
        self.endCursor = endCursor
        self.loadedSort = token.requestedSort
        self.failedRequestKind = nil
        requestLifecycle.finish(requestID: token.requestID, outcome: .success)
        return true
    }

    @discardableResult
    mutating func applyLoadMoreSuccess(
        _ token: NewsFeedRequestToken<Sort>,
        edges: [Edge],
        edgeID: (Edge) -> String,
        hasNextPage: Bool,
        endCursor: String?,
        taskCancelled: Bool = false
    ) -> Bool {
        guard token.kind == .loadMore, shouldAccept(token, taskCancelled: taskCancelled) else {
            finishCancelled(token)
            return false
        }

        let existingIDs = Set(self.edges.map(edgeID))
        self.edges.append(contentsOf: edges.filter { !existingIDs.contains(edgeID($0)) })
        self.hasNextPage = hasNextPage
        self.endCursor = endCursor
        self.failedRequestKind = nil
        requestLifecycle.finish(requestID: token.requestID, outcome: .success)
        return true
    }

    mutating func finishFailure(
        _ token: NewsFeedRequestToken<Sort>,
        message: String,
        taskCancelled: Bool = false
    ) {
        guard shouldAccept(token, taskCancelled: taskCancelled) else {
            finishCancelled(token)
            return
        }

        failedRequestKind = token.kind
        requestLifecycle.finish(requestID: token.requestID, outcome: .failure(message))
    }

    mutating func finishCancelled(_ token: NewsFeedRequestToken<Sort>) {
        requestLifecycle.finish(requestID: token.requestID, outcome: .cancelled)
    }
}

struct NewsStoryDetailRequestToken: Equatable {
    let requestID: Int
    let kind: NewsRequestKind
    let cursor: String?
}

struct NewsStoryDetailPayload<Story, Edge> {
    let story: Story?
    let sharingPosts: [Edge]
    let hasNextPage: Bool
    let endCursor: String?
}

struct NewsStoryDiscussionPage<Edge> {
    let edges: [Edge]
    let hasNextPage: Bool
    let endCursor: String?
}

struct NewsStoryDetailState<Story, Edge> {
    private(set) var story: Story?
    private(set) var sharingPosts: [Edge] = []
    private(set) var hasNextPage = false
    private(set) var endCursor: String?
    private(set) var requestLifecycle = NewsRequestLifecycle()
    private(set) var failedRequestKind: NewsRequestKind?
    private(set) var deletedPostIDs: Set<String> = []

    var isLoading: Bool {
        requestLifecycle.isLoading
    }

    var errorMessage: String? {
        requestLifecycle.errorMessage
    }

    var shouldLoadInitial: Bool {
        requestLifecycle.shouldLoadInitial
    }

    var canLoadMore: Bool {
        hasNextPage && endCursor != nil && !isLoading
    }

    /// The story shows no discussion rows, yet an older page may still hold
    /// displayable rows that the deletion fence did not filter.
    var needsFilteredContinuation: Bool {
        story != nil && FilteredPageContinuationPolicy.shouldContinue(
            visibleCount: sharingPosts.count,
            hasNextPage: hasNextPage,
            nextCursor: endCursor,
            isLoading: isLoading,
            hasError: errorMessage != nil
        )
    }

    var showsNotFound: Bool {
        requestLifecycle.hasLoadedInitial && !isLoading && errorMessage == nil && story == nil
    }

    var retryRequestKind: NewsRequestKind {
        failedRequestKind == .loadMore ? .loadMore : .refresh
    }

    @discardableResult
    mutating func beginRefresh() -> NewsStoryDetailRequestToken {
        let requestID = requestLifecycle.begin()
        failedRequestKind = nil
        return NewsStoryDetailRequestToken(requestID: requestID, kind: .refresh, cursor: nil)
    }

    mutating func beginLoadMore() -> NewsStoryDetailRequestToken? {
        guard canLoadMore, let endCursor else { return nil }
        let requestID = requestLifecycle.begin()
        failedRequestKind = nil
        return NewsStoryDetailRequestToken(requestID: requestID, kind: .loadMore, cursor: endCursor)
    }

    func shouldAccept(_ token: NewsStoryDetailRequestToken, taskCancelled: Bool) -> Bool {
        requestLifecycle.isCurrent(token.requestID) && !taskCancelled
    }

    mutating func applyRefreshResponse(
        _ token: NewsStoryDetailRequestToken,
        graphQLErrorMessage: String?,
        data: NewsStoryDetailPayload<Story, Edge>?,
        identity: (Edge) -> PostListItemIdentity,
        unknownErrorMessage: String = NSLocalizedString("common.error.unknown", comment: "Unknown error"),
        taskCancelled: Bool = false
    ) {
        guard token.kind == .refresh, shouldAccept(token, taskCancelled: taskCancelled) else {
            finishCancelled(token)
            return
        }

        if let graphQLErrorMessage {
            failedRequestKind = token.kind
            requestLifecycle.finish(requestID: token.requestID, outcome: .failure(graphQLErrorMessage))
            return
        }

        guard let data else {
            failedRequestKind = token.kind
            requestLifecycle.finish(requestID: token.requestID, outcome: .failure(unknownErrorMessage))
            return
        }

        if let loadedStory = data.story {
            story = loadedStory
            sharingPosts = filterDeletedPosts(data.sharingPosts, identity: identity)
            hasNextPage = data.hasNextPage
            endCursor = data.endCursor
        } else {
            story = nil
            sharingPosts = []
            hasNextPage = false
            endCursor = nil
        }

        failedRequestKind = nil
        requestLifecycle.finish(requestID: token.requestID, outcome: .success)
    }

    mutating func applyLoadMoreResponse(
        _ token: NewsStoryDetailRequestToken,
        graphQLErrorMessage: String?,
        hasData: Bool,
        page: NewsStoryDiscussionPage<Edge>?,
        edgeID: (Edge) -> String,
        identity: (Edge) -> PostListItemIdentity,
        unknownErrorMessage: String = NSLocalizedString("common.error.unknown", comment: "Unknown error"),
        taskCancelled: Bool = false
    ) {
        guard token.kind == .loadMore, shouldAccept(token, taskCancelled: taskCancelled) else {
            finishCancelled(token)
            return
        }

        if let graphQLErrorMessage {
            failedRequestKind = token.kind
            requestLifecycle.finish(requestID: token.requestID, outcome: .failure(graphQLErrorMessage))
            return
        }

        guard hasData else {
            failedRequestKind = token.kind
            requestLifecycle.finish(requestID: token.requestID, outcome: .failure(unknownErrorMessage))
            return
        }

        if let page {
            let existingIDs = Set(sharingPosts.map(edgeID))
            let incoming = filterDeletedPosts(page.edges, identity: identity).filter {
                !existingIDs.contains(edgeID($0))
            }
            sharingPosts.append(contentsOf: incoming)
            let madeProgress = FilteredPageContinuationPolicy.madeProgress(
                previousCursor: endCursor,
                nextCursor: page.endCursor,
                insertedCount: incoming.count
            )
            if madeProgress {
                hasNextPage = page.hasNextPage
                endCursor = page.endCursor
            } else {
                // A page that neither adds rows nor advances cannot continue.
                hasNextPage = false
            }
        } else {
            hasNextPage = false
            endCursor = nil
        }

        failedRequestKind = nil
        requestLifecycle.finish(requestID: token.requestID, outcome: .success)
    }

    mutating func finishFailure(
        _ token: NewsStoryDetailRequestToken,
        message: String,
        taskCancelled: Bool = false
    ) {
        guard shouldAccept(token, taskCancelled: taskCancelled) else {
            finishCancelled(token)
            return
        }

        failedRequestKind = token.kind
        requestLifecycle.finish(requestID: token.requestID, outcome: .failure(message))
    }

    mutating func finishCancelled(_ token: NewsStoryDetailRequestToken) {
        requestLifecycle.finish(requestID: token.requestID, outcome: .cancelled)
    }

    mutating func applyPostContentEvent(
        _ event: PostContentEvent,
        identity: (Edge) -> PostListItemIdentity
    ) {
        guard case let .postDeleted(postID) = event else { return }
        deletedPostIDs.insert(postID)

        let action = PostContentListEventRouter.route(
            event,
            host: .newsSharingPosts,
            rows: sharingPosts.map(identity),
            eventGeneration: 0,
            activeGeneration: 0
        )
        if case let .remove(rowIDs) = action {
            let removedRowIDs = Set(rowIDs)
            sharingPosts.removeAll { removedRowIDs.contains(identity($0).rowID) }
        }
    }

    private func filterDeletedPosts(
        _ incoming: [Edge],
        identity: (Edge) -> PostListItemIdentity
    ) -> [Edge] {
        incoming.filter { edge in
            let item = identity(edge)
            return !deletedPostIDs.contains(item.postID)
                && (item.displayedPostID.map { !deletedPostIDs.contains($0) } ?? true)
        }
    }
}

private struct NewsComposeSeed: Identifiable {
    let id = UUID()
    let content: String
}

private struct NewsModerationRetry {
    let penalty: HackersPub.NewsPenalty
    let storyID: String
}

// swiftlint:disable:next type_body_length
struct NewsView: View {
    @State private var feedState = NewsFeedState<NewsSortOption, HackersPub.NewsStoriesQuery.Data.NewsStories.Edge>(
        selectedSort: .popular
    )
    @State private var moderationState = NewsModerationPresentationState()
    @State private var moderationRetry: NewsModerationRetry?
    @State private var showingSettings = false
    @State private var showingAdmin = false
    @State private var composeSeed: NewsComposeSeed?

    @Environment(AuthManager.self) private var authManager
    @Environment(NavigationCoordinator.self) private var navigationCoordinator

    private var edges: [HackersPub.NewsStoriesQuery.Data.NewsStories.Edge] {
        feedState.edges
    }

    private var isLoading: Bool {
        feedState.isLoading
    }

    private var feedErrorMessage: String? {
        feedState.errorMessage
    }

    private var isModerator: Bool {
        moderationState.isModerator
    }

    var body: some View {
        NavigationStack(path: navigationCoordinator.pathBinding(for: .news)) {
            newsList
                .navigationTitle(NSLocalizedString("nav.news", comment: "News navigation title"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    NotificationsCompanionToolbarItem()

                    if NewsToolbarPolicy.showsProfile(isAuthenticated: authManager.isAuthenticated) {
                        ToolbarItem(placement: .topBarLeading) {
                            ViewerProfileButton()
                        }
                    }

                    if NewsToolbarPolicy.showsSettings(isAuthenticated: authManager.isAuthenticated) {
                        ToolbarItem(placement: .topBarLeading) {
                            Button {
                                showingSettings = true
                            } label: {
                                Label(
                                    NSLocalizedString("common.settings", comment: "Settings button"),
                                    systemImage: "gear"
                                )
                            }
                            .accessibilityIdentifier("news.settings")
                        }
                    }

                    if NewsToolbarPolicy.showsAdmin(
                        isAuthenticated: authManager.isAuthenticated,
                        isModerator: isModerator
                    ) {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                showingAdmin = true
                            } label: {
                                Label(NSLocalizedString("news.admin.title", comment: "News admin button"), systemImage: "shield")
                            }
                        }
                    }
                }
                .sheet(isPresented: $showingSettings) {
                    SettingsView()
                }
                .sheet(isPresented: $showingAdmin) {
                    NewsAdminView {
                        Task {
                            await refreshStories()
                        }
                    }
                }
                .sheet(item: $composeSeed) { seed in
                    ComposeView(initialContent: seed.content)
                }
                .navigationDestination(for: NavigationDestination.self) { destination in
                    switch destination {
                    case let .profile(handle):
                        ActorProfileViewWrapper(handle: handle)
                    case let .post(id):
                        PostDetailView(postId: id)
                    case let .newsStory(id):
                        NewsStoryDetailView(storyId: id)
                    }
                }
                .task {
                    guard feedState.shouldLoadInitial else { return }
                    await refreshStories()
                }
                .onChange(of: feedState.selectedSort) { _, _ in
                    feedState.resetForSortChange()
                    Task {
                        await refreshStories()
                    }
                }
                .alert(
                    NSLocalizedString("news.moderation.error.title", comment: "News moderation error title"),
                    isPresented: Binding(
                        get: { moderationState.error != nil },
                        set: { isPresented in
                            if !isPresented {
                                dismissModerationFailure()
                            }
                        }
                    )
                ) {
                    if let retry = moderationRetry, moderationState.error?.canRetry == true {
                        Button(NSLocalizedString("common.retry", comment: "Retry button")) {
                            Task {
                                await setPenalty(retry.penalty, for: retry.storyID)
                            }
                        }
                    }

                    Button(NSLocalizedString("compose.error.ok", comment: "OK button"), role: .cancel) {
                        dismissModerationFailure()
                    }
                } message: {
                    Text(moderationErrorMessage)
                }
        }
    }

    private var newsList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                sortPicker
                    .padding(.horizontal)
                    .padding(.vertical, 12)

                if isLoading && edges.isEmpty {
                    ProgressView(NSLocalizedString("timeline.loading", comment: "Loading indicator"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 48)
                } else if let feedErrorMessage, edges.isEmpty {
                    LoadFailureView(message: feedErrorMessage) {
                        Task {
                            await retryFailedRequest()
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                } else if edges.isEmpty {
                    ContentUnavailableView(
                        NSLocalizedString("news.empty.title", comment: "No news stories title"),
                        systemImage: "newspaper",
                        description: Text(NSLocalizedString("news.empty.description", comment: "No news stories description"))
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 48)
                } else {
                    ForEach(edges, id: \.node.id) { edge in
                        NewsStoryCardView(
                            story: edge.node,
                            isModerator: isModerator,
                            onShare: authManager.isAuthenticated ? {
                                composeSeed = NewsComposeSeed(content: "\(edge.node.url)\n\n")
                            } : nil,
                            onSetPenalty: { penalty in
                                Task {
                                    await setPenalty(penalty, for: edge.node.uuid)
                                }
                            }
                        )
                        .id(edge.node.id)
                        .onAppear {
                            if edge.node.id == edges.last?.node.id && feedState.canLoadMore {
                                Task {
                                    await loadMore()
                                }
                            }
                        }

                        Divider()
                    }

                    if isLoading {
                        HStack {
                            Spacer()
                            ProgressView()
                            Spacer()
                        }
                        .padding()
                    }

                    if let feedErrorMessage {
                        InlineLoadFailureView(message: feedErrorMessage) {
                            Task {
                                await retryFailedRequest()
                            }
                        }
                    }
                }
            }
            .padding(.top, 8)
        }
        .refreshable {
            await refreshStories()
        }
    }

    private var sortPicker: some View {
        Picker(NSLocalizedString("news.sort", comment: "News sort picker"), selection: $feedState.selectedSort) {
            ForEach(NewsSortOption.allCases) { option in
                Text(option.title).tag(option)
            }
        }
        .pickerStyle(.segmented)
    }

    private func retryFailedRequest() async {
        switch feedState.retryRequestKind {
        case .refresh:
            await refreshStories()
        case .loadMore:
            await loadMore()
        }
    }

    private func refreshStories() async {
        let token = feedState.beginRefresh()
        var finished = false
        defer {
            if !finished {
                feedState.finishCancelled(token)
            }
        }

        do {
            let response = try await apolloClient.fetch(
                query: HackersPub.NewsStoriesQuery(order: .some(token.requestedSort.order), after: nil, first: 25),
                cachePolicy: .networkOnly
            )
            guard feedState.shouldAccept(token, taskCancelled: Task.isCancelled) else { return }

            if let graphQLError = response.errors?.first {
                feedState.finishFailure(token, message: newsGraphQLErrorMessage(for: graphQLError))
                finished = true
                return
            }

            guard let data = response.data else {
                feedState.finishFailure(
                    token,
                    message: NSLocalizedString("common.error.unknown", comment: "Unknown error")
                )
                finished = true
                return
            }

            let connection = data.newsStories
            feedState.applyRefreshSuccess(
                token,
                edges: connection.edges,
                hasNextPage: connection.pageInfo.hasNextPage,
                endCursor: connection.pageInfo.endCursor
            )
            moderationState.updateModeratorStatus(data.viewer?.moderator ?? false)
            finished = true
        } catch where isNewsRequestCancellation(error) {
            // A cancelled view task must not surface an error or close the initial-load gate.
        } catch {
            guard feedState.shouldAccept(token, taskCancelled: Task.isCancelled) else { return }
            feedState.finishFailure(token, message: error.localizedDescription)
            finished = true
            print("Error loading news stories: \(error)")
        }
    }

    private func loadMore() async {
        guard let token = feedState.beginLoadMore(),
              let cursor = token.cursor
        else { return }

        var finished = false
        defer {
            if !finished {
                feedState.finishCancelled(token)
            }
        }

        do {
            let response = try await apolloClient.fetch(
                query: HackersPub.NewsStoriesQuery(
                    order: .some(token.requestedSort.order),
                    after: .some(cursor),
                    first: 25
                ),
                cachePolicy: .networkOnly
            )
            guard feedState.shouldAccept(token, taskCancelled: Task.isCancelled) else { return }

            if let graphQLError = response.errors?.first {
                feedState.finishFailure(token, message: newsGraphQLErrorMessage(for: graphQLError))
                finished = true
                return
            }

            guard let data = response.data else {
                feedState.finishFailure(
                    token,
                    message: NSLocalizedString("common.error.unknown", comment: "Unknown error")
                )
                finished = true
                return
            }

            let connection = data.newsStories
            feedState.applyLoadMoreSuccess(
                token,
                edges: connection.edges,
                edgeID: \.node.id,
                hasNextPage: connection.pageInfo.hasNextPage,
                endCursor: connection.pageInfo.endCursor
            )
            moderationState.updateModeratorStatus(data.viewer?.moderator ?? isModerator)
            finished = true
        } catch where isNewsRequestCancellation(error) {
            // A cancelled pagination task leaves the current feed usable without an error banner.
        } catch {
            guard feedState.shouldAccept(token, taskCancelled: Task.isCancelled) else { return }
            feedState.finishFailure(token, message: error.localizedDescription)
            finished = true
            print("Error loading more news stories: \(error)")
        }
    }

    private func setPenalty(_ penalty: HackersPub.NewsPenalty, for storyId: String) async {
        do {
            let response = try await apolloClient.perform(
                mutation: HackersPub.SetNewsScorePenaltyMutation(id: storyId, penalty: .case(penalty))
            )

            if let graphQLError = response.errors?.first {
                presentModerationFailure(
                    .graphQLError(newsGraphQLErrorMessage(for: graphQLError)),
                    penalty: penalty,
                    storyID: storyId
                )
                return
            }

            guard let result = response.data?.setNewsScorePenalty else {
                presentModerationFailure(.missingResult, penalty: penalty, storyID: storyId)
                return
            }

            if result.asPostLink != nil {
                dismissModerationFailure()
                await refreshStories()
            } else if result.asNotAuthenticatedError != nil {
                presentModerationFailure(.notAuthenticated, penalty: penalty, storyID: storyId)
            } else if result.asNotAuthorizedError != nil {
                presentModerationFailure(.notAuthorized, penalty: penalty, storyID: storyId)
            } else {
                presentModerationFailure(.missingResult, penalty: penalty, storyID: storyId)
            }
        } catch where isNewsRequestCancellation(error) {
            // A dismissed menu or departing view should not show an action error.
        } catch {
            presentModerationFailure(.network(error.localizedDescription), penalty: penalty, storyID: storyId)
            print("Error setting news penalty: \(error)")
        }
    }

    private func presentModerationFailure(
        _ failure: NewsModerationFailure,
        penalty: HackersPub.NewsPenalty,
        storyID: String
    ) {
        moderationState.record(failure)
        moderationRetry = failure.canRetry ? NewsModerationRetry(penalty: penalty, storyID: storyID) : nil
    }

    private func dismissModerationFailure() {
        moderationState.clearError()
        moderationRetry = nil
    }

    private var moderationErrorMessage: String {
        guard let failure = moderationState.error else { return "" }

        switch failure {
        case let .graphQLError(message), let .network(message):
            return message.nilIfBlank ?? NSLocalizedString("news.moderation.failed", comment: "News moderation failed")
        case .missingResult:
            return NSLocalizedString("news.moderation.missingResult", comment: "News moderation missing result")
        case .notAuthenticated:
            return NSLocalizedString("news.moderation.notAuthenticated", comment: "News moderation requires sign in")
        case .notAuthorized:
            return NSLocalizedString(
                "news.moderation.notAuthorized",
                comment: "News moderation requires moderator authorization"
            )
        }
    }
}

private struct NewsStoryCardView: View {
    let story: HackersPub.NewsStoriesQuery.Data.NewsStories.Edge.Node
    let isModerator: Bool
    let onShare: (() -> Void)?
    let onSetPenalty: (HackersPub.NewsPenalty) -> Void

    @Environment(ExternalURLRouter.self) private var externalURLRouter

    private var displayTitle: String {
        story.title?.nilIfBlank ?? host
    }

    private var host: String {
        NewsURLFormatter.host(from: story.url)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Button {
                        openExternalURL()
                    } label: {
                        Text(displayTitle)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 4) {
                        Text(host)
                        if let siteName = story.siteName?.nilIfBlank, siteName != host {
                            Text("·")
                            Text(siteName)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    if let description = story.description?.nilIfBlank {
                        Text(description)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }

                if let image = story.image, let url = URL(string: image.url) {
                    KFImage(url)
                        .placeholder {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(.quaternary)
                        }
                        .resizable()
                        .scaledToFill()
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .accessibilityLabel(image.alt ?? "")
                }
            }

            HStack(spacing: 12) {
                NavigationLink(value: NavigationDestination.newsStory(id: story.uuid)) {
                    Label(
                        String(format: NSLocalizedString("news.opinions.count", comment: "News discussion count"), story.discussionCount),
                        systemImage: "bubble.left.and.bubble.right"
                    )
                }
                .buttonStyle(.borderless)

                if let latestActivityAt = story.latestActivity {
                    Text(String(format: NSLocalizedString("news.lastActive", comment: "News last active"), DateFormatHelper.relativeTime(from: latestActivityAt)))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                if let onShare {
                    Button(action: onShare) {
                        Label(NSLocalizedString("news.shareLink", comment: "Share news link"), systemImage: "square.and.pencil")
                    }
                    .labelStyle(.iconOnly)
                    .accessibilityLabel(NSLocalizedString("news.shareLink", comment: "Share news link"))
                }

                if isModerator {
                    NewsModerationMenu(onSetPenalty: onSetPenalty)
                }
            }
            .font(.caption)
        }
        .padding()
        .contentShape(Rectangle())
    }

    private func openExternalURL() {
        guard let url = NewsExternalURLPolicy.allowedURL(from: story.url) else { return }
        externalURLRouter.open(url)
    }
}

private struct NewsModerationMenu: View {
    let onSetPenalty: (HackersPub.NewsPenalty) -> Void

    var body: some View {
        Menu {
            Button {
                onSetPenalty(.demote)
            } label: {
                Label(NSLocalizedString("news.moderation.demote", comment: "Demote news story"), systemImage: "arrow.down.forward")
            }

            Button(role: .destructive) {
                onSetPenalty(.bury)
            } label: {
                Label(NSLocalizedString("news.moderation.bury", comment: "Bury news story"), systemImage: "arrow.down.to.line")
            }

            Button {
                onSetPenalty(.none)
            } label: {
                Label(NSLocalizedString("news.moderation.clear", comment: "Clear news moderation penalty"), systemImage: "xmark.circle")
            }
        } label: {
            Image(systemName: "ellipsis")
                .frame(width: 30, height: 30)
        }
        .accessibilityLabel(NSLocalizedString("news.moderation.title", comment: "Moderate news story"))
    }
}

struct NewsStoryDetailView: View {
    let storyId: String

    @State private var detailState = NewsStoryDetailState<
        HackersPub.NewsStoryDetailQuery.Data.NewsStory,
        HackersPub.NewsStoryDetailQuery.Data.NewsStory.SharingPosts.Edge
    >()
    @State private var composeSeed: NewsComposeSeed?

    @Environment(AuthManager.self) private var authManager
    @Environment(ExternalURLRouter.self) private var externalURLRouter

    private var story: HackersPub.NewsStoryDetailQuery.Data.NewsStory? {
        detailState.story
    }

    private var sharingPosts: [HackersPub.NewsStoryDetailQuery.Data.NewsStory.SharingPosts.Edge] {
        detailState.sharingPosts
    }

    private var isLoading: Bool {
        detailState.isLoading
    }

    private var errorMessage: String? {
        detailState.errorMessage
    }

    var body: some View {
        Group {
            if isLoading && story == nil {
                ProgressView(NSLocalizedString("timeline.loading", comment: "Loading indicator"))
            } else if let errorMessage, story == nil {
                LoadFailureView(message: errorMessage) {
                    Task {
                        await retryFailedRequest()
                    }
                }
            } else if detailState.showsNotFound {
                ContentUnavailableView(
                    NSLocalizedString("news.detail.notFound.title", comment: "News story not found title"),
                    systemImage: "newspaper",
                    description: Text(NSLocalizedString("news.detail.notFound.description", comment: "News story not found description"))
                )
            } else if story == nil {
                ProgressView(NSLocalizedString("timeline.loading", comment: "Loading indicator"))
            } else {
                detailContent
            }
        }
        .navigationTitle(NSLocalizedString("nav.news", comment: "News navigation title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let story {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if authManager.isAuthenticated {
                        Button {
                            composeSeed = NewsComposeSeed(content: "\(story.url)\n\n")
                        } label: {
                            Label(NSLocalizedString("news.composeLink", comment: "Compose note with news link"), systemImage: "square.and.pencil")
                                .labelStyle(.iconOnly)
                        }
                        .accessibilityLabel(NSLocalizedString("news.composeLink", comment: "Compose note with news link"))
                    }

                    Button {
                        openExternalURL(story.url)
                    } label: {
                        Label(NSLocalizedString("news.openLink", comment: "Open news link"), systemImage: "safari")
                            .labelStyle(.iconOnly)
                    }
                    .accessibilityLabel(NSLocalizedString("news.openLink", comment: "Open news link"))
                }
            }
        }
        .sheet(item: $composeSeed) { seed in
            ComposeView(initialContent: seed.content)
        }
        .task {
            await FilteredPageContinuationPolicy.runOnAppearance(
                shouldLoadInitial: detailState.shouldLoadInitial,
                loadInitial: { await refreshStory() },
                continueThroughFilteredPages: { await continueThroughFilteredDiscussion() }
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: .postContentDidChange)) { notification in
            handlePostContentNotification(notification)
        }
    }

    private var detailContent: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if let story {
                    NewsStoryHeaderView(story: story)
                        .padding()
                }

                if sharingPosts.isEmpty && !isLoading {
                    ContentUnavailableView(
                        NSLocalizedString("news.discussion.empty.title", comment: "No news discussion title"),
                        systemImage: "bubble.left.and.bubble.right",
                        description: Text(NSLocalizedString("news.discussion.empty.description", comment: "No news discussion description"))
                    )
                    .padding(.vertical, 32)
                } else {
                    ForEach(sharingPosts, id: \.node.id) { edge in
                        PostView(
                            post: edge.node.fragments.postFields,
                            showAuthor: true,
                            enableSneakPeek: true,
                            contentRenderMode: .lightweightText
                        )
                        .padding()
                        .onAppear {
                            if edge.node.id == sharingPosts.last?.node.id && detailState.canLoadMore {
                                Task {
                                    await loadMore()
                                }
                            }
                        }

                        Divider()
                    }
                }

                if isLoading && story != nil {
                    HStack {
                        Spacer()
                        ProgressView()
                        Spacer()
                    }
                    .padding()
                }

                if let errorMessage, story != nil {
                    InlineLoadFailureView(message: errorMessage) {
                        Task {
                            await retryFailedRequest()
                        }
                    }
                }
            }
        }
        .refreshable {
            await refreshStory()
            await continueThroughFilteredDiscussion()
        }
    }

    @MainActor
    private func handlePostContentNotification(_ notification: Notification) {
        guard let event = PostContentEventCenter.event(from: notification) else { return }
        detailState.applyPostContentEvent(event) {
            postListItemIdentity(rowID: $0.node.id, post: $0.node.fragments.postFields)
        }
    }

    private func retryFailedRequest() async {
        switch detailState.retryRequestKind {
        case .refresh:
            await refreshStory()
        case .loadMore:
            await loadMore()
        }
        await continueThroughFilteredDiscussion()
    }

    /// Fetches older discussion pages while the deletion fence leaves the story
    /// without rows, because no rendered row exists to trigger load-more.
    private func continueThroughFilteredDiscussion() async {
        await FilteredPageContinuationPolicy.drain(
            needsContinuation: { detailState.needsFilteredContinuation },
            cursor: { detailState.endCursor },
            loadNext: { await loadMore() }
        )
    }

    private func refreshStory() async {
        let token = detailState.beginRefresh()
        var finished = false
        defer {
            if !finished {
                detailState.finishCancelled(token)
            }
        }

        do {
            let response = try await apolloClient.fetch(
                query: HackersPub.NewsStoryDetailQuery(id: storyId, after: nil, first: 20),
                cachePolicy: .networkOnly
            )
            guard detailState.shouldAccept(token, taskCancelled: Task.isCancelled) else { return }

            let graphQLErrorMessage = response.errors?.first.map(newsGraphQLErrorMessage(for:))
            let payload: NewsStoryDetailPayload<
                HackersPub.NewsStoryDetailQuery.Data.NewsStory,
                HackersPub.NewsStoryDetailQuery.Data.NewsStory.SharingPosts.Edge
            >? = response.data.map { data in
                let newsStory = data.newsStory
                return NewsStoryDetailPayload(
                    story: newsStory,
                    sharingPosts: newsStory?.sharingPosts.edges ?? [],
                    hasNextPage: newsStory?.sharingPosts.pageInfo.hasNextPage ?? false,
                    endCursor: newsStory?.sharingPosts.pageInfo.endCursor
                )
            }

            detailState.applyRefreshResponse(
                token,
                graphQLErrorMessage: graphQLErrorMessage,
                data: payload,
                identity: { postListItemIdentity(rowID: $0.node.id, post: $0.node.fragments.postFields) },
                taskCancelled: Task.isCancelled
            )
            finished = true
        } catch where isNewsRequestCancellation(error) {
            // A cancelled detail task must permit the next appearance to load it again.
        } catch {
            guard detailState.shouldAccept(token, taskCancelled: Task.isCancelled) else { return }
            detailState.finishFailure(token, message: error.localizedDescription)
            finished = true
            print("Error loading news story: \(error)")
        }
    }

    private func loadMore() async {
        guard let token = detailState.beginLoadMore(),
              let cursor = token.cursor
        else { return }

        var finished = false
        defer {
            if !finished {
                detailState.finishCancelled(token)
            }
        }

        do {
            let response = try await apolloClient.fetch(
                query: HackersPub.NewsStoryDetailQuery(id: storyId, after: .some(cursor), first: 20),
                cachePolicy: .networkOnly
            )
            guard detailState.shouldAccept(token, taskCancelled: Task.isCancelled) else { return }

            let graphQLErrorMessage = response.errors?.first.map(newsGraphQLErrorMessage(for:))
            let page = response.data?.newsStory.map { newsStory in
                NewsStoryDiscussionPage(
                    edges: newsStory.sharingPosts.edges,
                    hasNextPage: newsStory.sharingPosts.pageInfo.hasNextPage,
                    endCursor: newsStory.sharingPosts.pageInfo.endCursor
                )
            }

            detailState.applyLoadMoreResponse(
                token,
                graphQLErrorMessage: graphQLErrorMessage,
                hasData: response.data != nil,
                page: page,
                edgeID: \.node.id,
                identity: { postListItemIdentity(rowID: $0.node.id, post: $0.node.fragments.postFields) },
                taskCancelled: Task.isCancelled
            )
            finished = true
        } catch where isNewsRequestCancellation(error) {
            // A cancelled pagination task leaves the current discussion intact.
        } catch {
            guard detailState.shouldAccept(token, taskCancelled: Task.isCancelled) else { return }
            detailState.finishFailure(token, message: error.localizedDescription)
            finished = true
            print("Error loading more news discussion: \(error)")
        }
    }

    private func openExternalURL(_ value: String) {
        guard let url = NewsExternalURLPolicy.allowedURL(from: value) else { return }
        externalURLRouter.open(url)
    }
}

private struct NewsAdminView: View {
    let onDidUpdate: () -> Void

    @State private var status: HackersPub.NewsAdminQuery.Data.NewsScoreStatus?
    @State private var excludedPatterns: [HackersPub.NewsAdminQuery.Data.NewsExcludedPattern] = []
    @State private var penalizedStories: [HackersPub.NewsAdminQuery.Data.NewsPenalizedStory] = []
    @State private var patternInput = ""
    @State private var noteInput = ""
    @State private var loadState = NewsAdminLoadState()
    @State private var isAddingPattern = false
    @State private var isRecomputing = false

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if loadState.isLoading && !loadState.hasLoadedInitial {
                    ProgressView(NSLocalizedString("timeline.loading", comment: "Loading indicator"))
                } else if let initialErrorMessage = loadState.initialErrorMessage, loadState.showsInitialFailure {
                    LoadFailureView(message: initialErrorMessage) {
                        Task {
                            await fetchAdminState()
                        }
                    }
                } else {
                    adminList
                }
            }
            .navigationTitle(NSLocalizedString("news.admin.title", comment: "News admin title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(NSLocalizedString("common.done", comment: "Done button")) {
                        dismiss()
                    }
                }
            }
            .task {
                guard loadState.shouldLoadInitial else { return }
                await fetchAdminState()
            }
            .alert(
                NSLocalizedString("news.admin.actionError.title", comment: "News admin action error title"),
                isPresented: Binding(
                    get: { loadState.actionErrorMessage != nil },
                    set: { isPresented in
                        if !isPresented {
                            loadState.clearActionError()
                        }
                    }
                )
            ) {
                Button(NSLocalizedString("compose.error.ok", comment: "OK button"), role: .cancel) {
                    loadState.clearActionError()
                }
            } message: {
                Text(loadState.actionErrorMessage ?? "")
            }
        }
    }

    private var adminList: some View {
        List {
            if let refreshErrorMessage = loadState.refreshErrorMessage {
                Section {
                    Text(refreshErrorMessage)
                        .foregroundStyle(.red)

                    Button(NSLocalizedString("common.retry", comment: "Retry button")) {
                        Task {
                            await fetchAdminState()
                        }
                    }
                }
            }

            Section {
                if let status {
                    LabeledContent(
                        NSLocalizedString("news.admin.scoredLinks", comment: "Scored links label"),
                        value: String(status.scoredLinkCount)
                    )

                    LabeledContent(NSLocalizedString("news.admin.lastRecomputed", comment: "Last recomputed label")) {
                        if let lastRecomputedAt = status.lastRecomputedAt {
                            Text(DateFormatHelper.relativeTime(from: lastRecomputedAt))
                        } else {
                            Text(NSLocalizedString("news.admin.never", comment: "Never recomputed"))
                        }
                    }
                } else {
                    Text(NSLocalizedString("news.admin.notAvailable", comment: "News admin unavailable"))
                        .foregroundStyle(.secondary)
                }

                Button {
                    Task {
                        await recomputeScores()
                    }
                } label: {
                    if isRecomputing {
                        ProgressView()
                    } else {
                        Label(NSLocalizedString("news.admin.recompute", comment: "Recompute news scores"), systemImage: "arrow.clockwise")
                    }
                }
                .disabled(isRecomputing)
            } header: {
                Text(NSLocalizedString("news.admin.scores", comment: "News scores section"))
            } footer: {
                Text(NSLocalizedString("news.admin.recompute.description", comment: "Recompute news scores description"))
            }

            Section {
                TextField(NSLocalizedString("news.admin.pattern", comment: "News excluded pattern field"), text: $patternInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)

                TextField(NSLocalizedString("news.admin.note", comment: "News excluded note field"), text: $noteInput)

                Button {
                    Task {
                        await addPattern()
                    }
                } label: {
                    if isAddingPattern {
                        ProgressView()
                    } else {
                        Label(NSLocalizedString("news.admin.addPattern", comment: "Add news excluded pattern"), systemImage: "plus")
                    }
                }
                .disabled(isAddingPattern || patternInput.nilIfBlank == nil)
            } header: {
                Text(NSLocalizedString("news.admin.excludedPatterns", comment: "Excluded patterns section"))
            } footer: {
                Text(NSLocalizedString("news.admin.excludedPatterns.description", comment: "Excluded patterns description"))
            }

            Section {
                if excludedPatterns.isEmpty {
                    Text(NSLocalizedString("news.admin.noPatterns", comment: "No excluded patterns"))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(excludedPatterns, id: \.id) { pattern in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(pattern.pattern)
                                .font(.callout.monospaced())
                            if let note = pattern.note?.nilIfBlank {
                                Text(note)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Text(DateFormatHelper.relativeTime(from: pattern.created))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                Task {
                                    await removePattern(id: pattern.id)
                                }
                            } label: {
                                Label(NSLocalizedString("common.delete", comment: "Delete button"), systemImage: "trash")
                            }
                        }
                    }
                }
            }

            Section {
                if penalizedStories.isEmpty {
                    Text(NSLocalizedString("news.admin.noPenalizedStories", comment: "No penalized stories"))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(penalizedStories, id: \.id) { story in
                        NavigationLink {
                            NewsStoryDetailView(storyId: story.uuid)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(story.title?.nilIfBlank ?? NewsURLFormatter.host(from: story.url))
                                    .font(.headline)
                                    .lineLimit(2)

                                HStack(spacing: 4) {
                                    Text(NewsURLFormatter.host(from: story.url))
                                    if let penalty = story.penalty?.value {
                                        Text("·")
                                        Text(title(for: penalty))
                                    }
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions {
                            Button {
                                Task {
                                    await clearPenalty(for: story.uuid)
                                }
                            } label: {
                                Label(NSLocalizedString("news.admin.clearPenalty", comment: "Clear news penalty"), systemImage: "xmark.circle")
                            }
                        }
                    }
                }
            } header: {
                Text(NSLocalizedString("news.admin.penalizedStories", comment: "Penalized stories section"))
            } footer: {
                Text(NSLocalizedString("news.admin.penalizedStories.description", comment: "Penalized stories description"))
            }
        }
        .refreshable {
            await fetchAdminState()
        }
    }

    private func fetchAdminState() async {
        let requestID = loadState.begin()
        var outcome: NewsRequestOutcome = .cancelled
        defer {
            loadState.finish(requestID: requestID, outcome: outcome)
        }

        do {
            let response = try await apolloClient.fetch(
                query: HackersPub.NewsAdminQuery(),
                cachePolicy: .networkOnly
            )
            guard loadState.isCurrent(requestID), !Task.isCancelled else { return }

            if let error = response.errors?.first {
                outcome = .failure(error.localizedDescription)
                return
            }

            guard response.data?.viewer?.moderator == true else {
                outcome = .failure(NSLocalizedString("news.admin.notAuthorized", comment: "News admin not authorized"))
                return
            }

            status = response.data?.newsScoreStatus
            excludedPatterns = response.data?.newsExcludedPatterns ?? []
            penalizedStories = response.data?.newsPenalizedStories ?? []
            outcome = .success
        } catch where isNewsRequestCancellation(error) {
            // The sheet can be dismissed while the initial request is in flight.
        } catch {
            guard loadState.isCurrent(requestID), !Task.isCancelled else { return }
            outcome = .failure(error.localizedDescription)
            print("Error loading news admin state: \(error)")
        }
    }

    private func recomputeScores() async {
        isRecomputing = true
        defer { isRecomputing = false }

        do {
            let response = try await apolloClient.perform(mutation: HackersPub.RecomputeNewsScoresMutation())
            guard response.data?.recomputeNewsScores.asRecomputeNewsScoresPayload != nil else {
                loadState.recordActionFailure(
                    NSLocalizedString(
                        "news.admin.recompute.failed",
                        comment: "Recompute news scores failed"
                    )
                )
                return
            }

            loadState.clearActionError()
            await fetchAdminState()
            onDidUpdate()
        } catch {
            loadState.recordActionFailure(error.localizedDescription)
            print("Error recomputing news scores: \(error)")
        }
    }

    private func addPattern() async {
        guard let pattern = patternInput.nilIfBlank else { return }
        let note = noteInput.nilIfBlank
        isAddingPattern = true
        defer { isAddingPattern = false }

        do {
            let response = try await apolloClient.perform(
                mutation: HackersPub.AddNewsExcludedPatternMutation(
                    pattern: pattern,
                    note: note.map { .some($0) } ?? .none
                )
            )

            guard response.data?.addNewsExcludedPattern.asNewsExcludedPattern != nil else {
                loadState.recordActionFailure(
                    NSLocalizedString(
                        "news.admin.addPattern.failed",
                        comment: "Add excluded pattern failed"
                    )
                )
                return
            }

            loadState.clearActionError()
            patternInput = ""
            noteInput = ""
            await fetchAdminState()
            onDidUpdate()
        } catch {
            loadState.recordActionFailure(error.localizedDescription)
            print("Error adding news excluded pattern: \(error)")
        }
    }

    private func removePattern(id: String) async {
        do {
            let response = try await apolloClient.perform(mutation: HackersPub.RemoveNewsExcludedPatternMutation(id: id))
            guard response.data?.removeNewsExcludedPattern.asRemoveNewsExcludedPatternPayload != nil else {
                loadState.recordActionFailure(
                    NSLocalizedString(
                        "news.admin.removePattern.failed",
                        comment: "Remove excluded pattern failed"
                    )
                )
                return
            }

            loadState.clearActionError()
            await fetchAdminState()
            onDidUpdate()
        } catch {
            loadState.recordActionFailure(error.localizedDescription)
            print("Error removing news excluded pattern: \(error)")
        }
    }

    private func clearPenalty(for storyId: String) async {
        do {
            let response = try await apolloClient.perform(
                mutation: HackersPub.SetNewsScorePenaltyMutation(id: storyId, penalty: .case(.none))
            )
            guard response.data?.setNewsScorePenalty?.asPostLink != nil else {
                loadState.recordActionFailure(
                    NSLocalizedString(
                        "news.admin.clearPenalty.failed",
                        comment: "Clear news penalty failed"
                    )
                )
                return
            }

            loadState.clearActionError()
            await fetchAdminState()
            onDidUpdate()
        } catch {
            loadState.recordActionFailure(error.localizedDescription)
            print("Error clearing news penalty: \(error)")
        }
    }

    private func title(for penalty: HackersPub.NewsPenalty) -> String {
        switch penalty {
        case .bury:
            return NSLocalizedString("news.penalty.bury", comment: "Bury penalty")
        case .demote:
            return NSLocalizedString("news.penalty.demote", comment: "Demote penalty")
        case .none:
            return NSLocalizedString("news.penalty.none", comment: "No penalty")
        }
    }
}

private struct NewsStoryHeaderView: View {
    let story: HackersPub.NewsStoryDetailQuery.Data.NewsStory

    private var title: String {
        story.title?.nilIfBlank ?? host
    }

    private var host: String {
        NewsURLFormatter.host(from: story.url)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let image = story.image, let url = URL(string: image.url) {
                KFImage(url)
                    .placeholder {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(.quaternary)
                    }
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .accessibilityLabel(image.alt ?? "")
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(host)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                Text(title)
                    .font(.title2.bold())
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let description = story.description?.nilIfBlank {
                    Text(description)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Label(
                    String(format: NSLocalizedString("news.opinions.count", comment: "News discussion count"), story.discussionCount),
                    systemImage: "bubble.left.and.bubble.right"
                )

                if let latestActivityAt = story.latestActivity {
                    Label(
                        String(format: NSLocalizedString("news.lastActive", comment: "News last active"), DateFormatHelper.relativeTime(from: latestActivityAt)),
                        systemImage: "clock"
                    )
                }

                if let firstSharedAt = story.firstShared {
                    Label(
                        String(format: NSLocalizedString("news.firstShared", comment: "News first shared"), DateFormatHelper.relativeTime(from: firstSharedAt)),
                        systemImage: "calendar"
                    )
                }

                sourceBreakdown
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }

    private var sourceBreakdown: some View {
        HStack(spacing: 8) {
            if story.sourceBreakdown.local > 0 {
                Text(String(format: NSLocalizedString("news.source.local", comment: "Local news source count"), story.sourceBreakdown.local))
            }
            if story.sourceBreakdown.remote > 0 {
                Text(String(format: NSLocalizedString("news.source.remote", comment: "Remote news source count"), story.sourceBreakdown.remote))
            }
            if story.sourceBreakdown.bluesky > 0 {
                Text(String(format: NSLocalizedString("news.source.bluesky", comment: "Bluesky news source count"), story.sourceBreakdown.bluesky))
            }
        }
    }
}

private enum NewsURLFormatter {
    static func host(from value: String) -> String {
        guard let host = URL(string: value)?.host else { return value }
        return host.replacingOccurrences(of: #"^www\."#, with: "", options: .regularExpression)
    }
}
