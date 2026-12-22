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
    @State private var feed = NewsFeedController()
    @State private var moderationRetry: NewsModerationRetry?
    @State private var showingSettings = false
    @State private var showingAdmin = false
    @State private var composeSeed: NewsComposeSeed?

    @Environment(AuthManager.self) private var authManager
    @Environment(NavigationCoordinator.self) private var navigationCoordinator

    private var isModerator: Bool {
        feed.moderation.isModerator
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
                            await feed.stories.refresh()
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
                .task(id: feed.selectedSort) {
                    await feed.stories.loadIfNeeded()
                }
                .alert(
                    NSLocalizedString("news.moderation.error.title", comment: "News moderation error title"),
                    isPresented: Binding(
                        get: { feed.moderation.error != nil },
                        set: { isPresented in
                            if !isPresented {
                                dismissModerationFailure()
                            }
                        }
                    )
                ) {
                    if let retry = moderationRetry, feed.moderation.error?.canRetry == true {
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

                let edges = feed.stories.rows
                let loader = feed.stories.loader
                if !edges.isEmpty {
                    if let error = loader.refreshError {
                        RefreshErrorBanner(error: error, retry: refreshStories)
                    }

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

                        Divider()
                    }

                    PagingFooter(loader: loader)
                } else if case let .failed(.first, error) = loader.phase {
                    LoadFailureView(message: error.localizedDescription, retry: loader.retry)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                } else if loader.phase == .exhausted {
                    ContentUnavailableView(
                        NSLocalizedString("news.empty.title", comment: "No news stories title"),
                        systemImage: "newspaper",
                        description: Text(NSLocalizedString("news.empty.description", comment: "No news stories description"))
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 48)
                } else {
                    ProgressView(NSLocalizedString("timeline.loading", comment: "Loading indicator"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 48)
                }
            }
            .padding(.top, 8)
        }
        .refreshable {
            await feed.stories.refresh()
        }
    }

    private var sortPicker: some View {
        Picker(NSLocalizedString("news.sort", comment: "News sort picker"), selection: $feed.selectedSort) {
            ForEach(NewsSortOption.allCases) { option in
                Text(option.title).tag(option)
            }
        }
        .pickerStyle(.segmented)
    }

    private func refreshStories() {
        Task {
            await feed.stories.refresh()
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
                await feed.stories.refresh()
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
        feed.moderation.record(failure)
        moderationRetry = failure.canRetry ? NewsModerationRetry(penalty: penalty, storyID: storyID) : nil
    }

    private func dismissModerationFailure() {
        feed.moderation.clearError()
        moderationRetry = nil
    }

    private var moderationErrorMessage: String {
        guard let failure = feed.moderation.error else { return "" }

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
    @State private var detail: NewsStoryDetailController
    @State private var composeSeed: NewsComposeSeed?

    @Environment(AuthManager.self) private var authManager
    @Environment(ExternalURLRouter.self) private var externalURLRouter

    init(storyId: String) {
        _detail = State(initialValue: NewsStoryDetailController(storyID: storyId))
    }

    private var story: NewsStoryDetail? {
        detail.story
    }

    var body: some View {
        Group {
            if let story {
                detailContent(story)
            } else if case let .failed(.first, error) = detail.discussion.loader.phase {
                LoadFailureView(message: error.localizedDescription, retry: detail.discussion.loader.retry)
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
            await detail.discussion.loadIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: .postContentDidChange)) { notification in
            detail.visibility.handlePostContentNotification(notification)
        }
    }

    private func detailContent(_ story: NewsStoryDetail) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if let error = detail.discussion.loader.refreshError {
                    RefreshErrorBanner(error: error) {
                        Task {
                            await detail.discussion.refresh()
                        }
                    }
                }

                NewsStoryHeaderView(story: story)
                    .padding()

                let posts = detail.visiblePosts
                if posts.isEmpty, detail.discussion.loader.phase == .exhausted {
                    ContentUnavailableView(
                        NSLocalizedString("news.discussion.empty.title", comment: "No news discussion title"),
                        systemImage: "bubble.left.and.bubble.right",
                        description: Text(NSLocalizedString("news.discussion.empty.description", comment: "No news discussion description"))
                    )
                    .padding(.vertical, 32)
                } else {
                    PostRowsView(posts: posts, loader: detail.discussion.loader)
                }
            }
        }
        .refreshable {
            await detail.discussion.refresh()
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
