import Apollo
import Foundation
import Observation

// swiftlint:disable file_length

func timelineGraphQLErrorMessages(_ errors: [GraphQLError]?) -> [String] {
    errors?.map { $0.message ?? $0.localizedDescription } ?? []
}

func isTimelineCancellation(_ error: Error) -> Bool {
    if error is CancellationError || Task.isCancelled {
        return true
    }

    guard let urlError = error as? URLError else { return false }
    return urlError.code == .cancelled
}

/// The server refuses timeline pages with more posts.
private let maximumTimelinePageSize = 250

func applyTimelinePostContentEvent<Edge>(
    _ event: PostContentEvent,
    host: PostContentListHost = .timeline,
    to state: inout TimelineState<Edge>,
    identity: (Edge) -> PostListItemIdentity
) {
    if case let .postDeleted(postID) = event {
        state.recordDeletedPost(id: postID)
    }

    let action = PostContentListEventRouter.route(
        event,
        host: host,
        rows: state.edges.map(identity),
        eventGeneration: 0,
        activeGeneration: 0
    )
    guard case let .remove(rowIDs) = action else { return }

    state.removeEdges(withIdentifiers: Set(rowIDs)) { identity($0).rowID }
}

enum TimelineStalenessPolicy {
    /// How long a feed counts as current after its top was loaded.
    static let interval: TimeInterval = 5 * 60
}

struct TimelineFeedConnection<Edge> {
    let edges: [Edge]
    let pageInfo: TimelinePageInfo
}

struct TimelineFeedResponse<Edge> {
    let connection: TimelineFeedConnection<Edge>?
    let errorMessages: [String]
    var isCached = false
}

struct TimelineFeedSource<Edge> {
    typealias InitialResponseHandler = @MainActor (TimelineFeedResponse<Edge>) -> Void
    typealias InitialFetcher = @MainActor (@escaping InitialResponseHandler) async throws -> Void
    typealias RefreshPageFetcher = @MainActor (_ count: Int) async throws -> TimelineFeedResponse<Edge>
    typealias PaginationFetcher = @MainActor (String) async throws -> TimelineFeedResponse<Edge>

    let fetchInitial: InitialFetcher
    let fetchRefreshPage: RefreshPageFetcher
    let fetchOlder: PaginationFetcher
    let fetchNewer: PaginationFetcher
    let identifier: (Edge) -> String
    let cursor: (Edge) -> String
    let identity: (Edge) -> PostListItemIdentity
    let errorFallback: String
    var host: PostContentListHost = .timeline
    var subject: (Edge) -> PostRowSubject = { _ in PostRowSubject() }
    var seed: (Edge) -> PostInteractionSeed? = { _ in nil }
}

@Observable
@MainActor
// The lifecycle methods share request ownership and cancellation invariants.
// swiftlint:disable:next type_body_length
final class TimelineFeedController<Edge> {
    private let source: TimelineFeedSource<Edge>
    private let pageSize: Int
    private let refreshReplayDriver = RefreshReplayDriver()
    private let taskOwner = TimelineViewTaskOwner()

    @ObservationIgnored private let visibility: PostRowVisibility
    @ObservationIgnored private let now: () -> Date
    /// When the server last told what is at the top of the feed.
    @ObservationIgnored private var topCheckedAt: Date?
    /// The server has posts above the loaded ones.
    private(set) var hasNewPosts = false

    private(set) var timelineState = TimelineState<Edge>()
    /// Kept here so that a feed that is switched away from keeps its place.
    var scrollPositionID: String?

    /// The state without the rows that must not be shown: deleted posts, posts of
    /// blocked actors and, in bookmarks, posts that are no longer bookmarked. A
    /// row returns if the change behind it is rolled back.
    var visibleState: TimelineState<Edge> {
        var state = timelineState
        state.removeEdges(where: isHidden)
        return state
    }

    var hasActiveSupervisor: Bool {
        refreshReplayDriver.hasActiveSupervisor
    }

    init(
        source: TimelineFeedSource<Edge>,
        pageSize: Int = 20,
        visibility: PostRowVisibility = PostRowVisibility(),
        now: @escaping () -> Date = { .now }
    ) {
        self.source = source
        self.now = now
        self.visibility = visibility
        self.pageSize = pageSize
    }

    func supervise(initialLoadEnabled: Bool = true) async {
        await taskOwner.supervise { [weak self] in
            guard let self else { return }

            await self.refreshReplayDriver.supervise(
                initialOperation: { owner in
                    let shouldLoadInitial = self.refreshReplayDriver.withActiveOwner(owner) {
                        self.timelineState.discardStaleRequestForNewOwner()
                        return self.timelineState.shouldLoadInitial
                    } ?? false
                    guard initialLoadEnabled else { return }
                    await FilteredPageContinuationPolicy.runOnAppearance(
                        shouldLoadInitial: shouldLoadInitial,
                        loadInitial: { await self.loadInitial(owner: owner) },
                        continueThroughFilteredPages: { await self.continueThroughFilteredPages() }
                    )
                },
                isBusy: { self.timelineState.isLoading },
                operation: { owner in
                    await self.performNotificationRefresh(owner: owner)
                }
            )
        }
    }

    func cancelAll() {
        taskOwner.cancelAll()
    }

    func requestRefresh() {
        refreshReplayDriver.request()
    }

    func triggerRefresh() {
        requestRefresh()
    }

    func retry() {
        let failedKind = timelineState.failedRequestKind
        taskOwner.startRequest { [weak self] in
            guard let self else { return }
            switch failedKind {
            case .older where self.timelineState.hasNextPage && self.timelineState.endCursor != nil:
                await self.loadMorePage()
                await self.continueThroughFilteredPages()
            case .newer where self.timelineState.hasPreviousPage
                && (self.timelineState.pendingNewerCursor ?? self.timelineState.startCursor) != nil:
                await self.loadNewerPage()
            default:
                // Already in a task of its own. Waiting for another one would keep this request
                // open after the refresh, and a load of more posts right then would be ignored.
                await self.performRefresh()
            }
        }
    }

    func loadMore() {
        taskOwner.startRequest { [weak self] in
            guard let self else { return }
            await self.loadMorePage()
            await self.continueThroughFilteredPages()
        }
    }

    func loadNewer() {
        taskOwner.startRequest { [weak self] in
            guard let self else { return }
            await self.loadNewerPage()
        }
    }

    /// Finishes even if the caller is cancelled: SwiftUI cancels a pull to refresh as soon as the list
    /// is drawn again, which the start of the refresh itself causes.
    func refresh() async {
        await Task { await performRefresh() }.value
    }

    private func performRefresh() async {
        guard let owner = refreshReplayDriver.currentOwner else { return }

        if timelineState.edges.isEmpty, timelineState.shouldLoadInitial {
            await loadInitial(owner: owner)
            await continueThroughFilteredPages()
            return
        }

        let request = refreshReplayDriver.withActiveOwner(owner) {
            timelineState.beginRefresh()
        } ?? nil
        guard let request else { return }
        _ = await fetchFreshExtent(for: request, owner: owner)
        await continueThroughFilteredPages()
    }

    /// Looks for posts above a feed that has not been updated for a while. The
    /// rows stay as they are until the reader asks for the new ones.
    func checkForNewPosts() async {
        guard source.host != .bookmarks, !hasNewPosts, !timelineState.isLoading,
              let checkedAt = topCheckedAt,
              now().timeIntervalSince(checkedAt) >= TimelineStalenessPolicy.interval
        else { return }
        guard let cursor = timelineState.startCursor else {
            // An empty feed has no place to lose.
            requestRefresh()
            return
        }
        // A failed check is repeated on the next return.
        guard let response = try? await seeding({ try await source.fetchNewer(cursor) }),
              let connection = response.connection,
              topCheckedAt == checkedAt, timelineState.startCursor == cursor
        else { return }
        topCheckedAt = now()
        hasNewPosts = connection.edges.contains { !isHidden($0) }
    }

    func showNewPosts() async {
        await refresh()
        if !hasNewPosts {
            scrollPositionID = visibleState.edges.first.map(source.identifier)
        }
    }

    func handlePostContentNotification(_ notification: Notification) {
        guard let event = PostContentEventCenter.event(from: notification) else { return }
        applyTimelinePostContentEvent(
            event,
            host: source.host,
            to: &timelineState,
            identity: source.identity
        )
        if case .bookmarkChanged(_, isBookmarked: true) = event,
           source.host == .bookmarks,
           timelineState.hasLoadedInitial || timelineState.isLoading {
            requestRefresh()
        }
    }

    private func loadInitial(owner explicitOwner: RefreshReplayOwner? = nil) async {
        guard let owner = explicitOwner ?? refreshReplayDriver.currentOwner else { return }
        let request = refreshReplayDriver.withActiveOwner(owner) {
            timelineState.beginInitial()
        } ?? nil
        guard let request else { return }
        var outcome: TimelineRequestOutcome = .cancelled
        var receivedUsableResponse = false

        defer {
            finishRequestIfOwnerIsActive(request, outcome: outcome, owner: owner)
        }

        do {
            let generation = visibility.interactions.beginFetch()
            try await source.fetchInitial { response in
                self.seed(response, generation: generation)
                guard self.timelineState.isCurrent(request),
                      self.refreshReplayDriver.isActive(owner),
                      !Task.isCancelled
                else {
                    return
                }

                guard let responseOutcome = self.refreshReplayDriver.withActiveOwner(owner, perform: {
                    self.applyInitialResponse(
                        response,
                        request: request,
                        receivedUsableResponse: &receivedUsableResponse
                    )
                }) else {
                    return
                }
                outcome = responseOutcome
            }
        } catch {
            guard timelineState.isCurrent(request),
                  refreshReplayDriver.isActive(owner),
                  !isTimelineCancellation(error)
            else {
                return
            }
            outcome = timelineState.edges.isEmpty ? .failure(message(for: error)) : .partialSuccess(message(for: error))
        }
    }

    private func finishRequestIfOwnerIsActive(
        _ request: TimelineRequestToken,
        outcome: TimelineRequestOutcome,
        owner: RefreshReplayOwner,
        signalBusyRelease: Bool = true
    ) {
        _ = refreshReplayDriver.withActiveOwner(owner) {
            timelineState.finish(request, outcome: outcome)
        }
        if signalBusyRelease {
            refreshReplayDriver.notifyBusyReleased(owner: owner)
        }
    }

    private func applyInitialResponse(
        _ response: TimelineFeedResponse<Edge>,
        request: TimelineRequestToken,
        receivedUsableResponse: inout Bool
    ) -> TimelineRequestOutcome {
        let disposition = responseDisposition(for: response)

        switch disposition {
        case .usable, .usableWithWarning:
            guard let connection = response.connection else { return .failure(source.errorFallback) }
            _ = timelineState.applyRefreshSnapshot(
                TimelineRefreshSnapshot(
                    edges: timelineState.filteringDeleted(connection.edges, identity: source.identity),
                    pageInfo: connection.pageInfo,
                    isPartial: disposition == .usableWithWarning
                ),
                identifier: source.identifier,
                for: request
            )
            receivedUsableResponse = true
            if !response.isCached {
                topWasLoaded()
            }
            return disposition == .usable ? .success : .partialSuccess(TimelineRefreshWarning.localizedMessage)
        case .failure:
            return receivedUsableResponse || !timelineState.edges.isEmpty
                ? .partialSuccess(TimelineRefreshWarning.localizedMessage)
                : .failure(source.errorFallback)
        }
    }

    private func performNotificationRefresh(owner: RefreshReplayOwner) async -> RefreshReplayOperationResult {
        guard refreshReplayDriver.isActive(owner), !Task.isCancelled else { return .cancelled }
        let request = refreshReplayDriver.withActiveOwner(owner) {
            timelineState.beginRefresh()
        } ?? nil
        guard let request else { return .deferred }
        let result = await fetchFreshExtent(for: request, owner: owner, signalBusyReleaseAfterFinish: false)
        if result == .completed {
            await continueThroughFilteredPages()
        }
        return result
    }

    private func fetchFreshExtent(
        for request: TimelineRequestToken,
        owner: RefreshReplayOwner,
        signalBusyReleaseAfterFinish: Bool = true
    ) async -> RefreshReplayOperationResult {
        var outcome: TimelineRequestOutcome = .cancelled
        var operationResult = RefreshReplayOperationResult.cancelled

        defer {
            finishRequestIfOwnerIsActive(
                request,
                outcome: outcome,
                owner: owner,
                signalBusyRelease: signalBusyReleaseAfterFinish
            )
        }

        do {
            let count = min(max(timelineState.edges.count, pageSize), maximumTimelinePageSize)
            let response = try await seeding { try await source.fetchRefreshPage(count) }
            guard timelineState.isCurrent(request),
                  !Task.isCancelled,
                  refreshReplayDriver.isActive(owner)
            else { return .cancelled }
            guard let connection = response.connection else {
                throw ServiceResponseError.unexpectedResponse
            }

            guard let refreshOutcome = refreshReplayDriver.withActiveOwner(owner, perform: {
                applyRefreshedFirstPage(connection, isPartial: !response.errorMessages.isEmpty, request: request)
            }) else { return .cancelled }
            outcome = refreshOutcome
            operationResult = .completed
        } catch {
            guard timelineState.isCurrent(request),
                  !isTimelineCancellation(error),
                  refreshReplayDriver.isActive(owner)
            else {
                return .cancelled
            }
            outcome = timelineState.edges.isEmpty ? .failure(message(for: error)) : .partialSuccess(message(for: error))
            operationResult = .completed
        }
        return operationResult
    }

    private func applyRefreshedFirstPage(
        _ connection: TimelineFeedConnection<Edge>,
        isPartial: Bool,
        request: TimelineRequestToken
    ) -> TimelineRequestOutcome {
        let edges = timelineState.filteringDeleted(connection.edges, identity: source.identity)
        topWasLoaded()
        guard isPartial else {
            timelineState.mergeFirstPage(
                edges,
                pageInfo: connection.pageInfo,
                identifier: source.identifier,
                cursor: source.cursor,
                for: request
            )
            return .success
        }
        timelineState.applyRefreshSnapshot(
            TimelineRefreshSnapshot(edges: edges, pageInfo: connection.pageInfo, isPartial: true),
            identifier: source.identifier,
            for: request
        )
        return .partialSuccess(TimelineRefreshWarning.localizedMessage)
    }

    private func topWasLoaded() {
        topCheckedAt = now()
        hasNewPosts = false
    }

    private func loadMorePage() async {
        guard let owner = refreshReplayDriver.currentOwner else { return }
        let request = refreshReplayDriver.withActiveOwner(owner) {
            timelineState.beginMore()
        } ?? nil
        guard let request, let cursor = timelineState.endCursor else { return }
        var outcome: TimelineRequestOutcome = .cancelled

        defer {
            finishRequestIfOwnerIsActive(request, outcome: outcome, owner: owner)
        }

        do {
            let response = try await seeding { try await source.fetchOlder(cursor) }
            guard timelineState.isCurrent(request),
                  refreshReplayDriver.isActive(owner),
                  !Task.isCancelled
            else {
                return
            }

            guard let responseOutcome = refreshReplayDriver.withActiveOwner(owner, perform: {
                applyMoreResponse(response, request: request)
            }) else {
                return
            }
            outcome = responseOutcome
        } catch {
            guard timelineState.isCurrent(request),
                  refreshReplayDriver.isActive(owner),
                  !isTimelineCancellation(error)
            else {
                return
            }
            outcome = .partialSuccess(message(for: error))
        }
    }
}

private extension TimelineFeedController {
    /// Safe to show: it never contains the server's or the system's own text.
    func message(for error: any Error) -> String {
        UserFacingErrorMapper.map(error, context: source.host == .bookmarks ? .bookmarks : .timeline)
            .localizedDescription
    }

    func isHidden(_ edge: Edge) -> Bool {
        let subject = source.subject(edge)
        if source.host == .bookmarks,
           let id = subject.interactionID,
           visibility.interactions.entry(forID: id)?.viewerHasBookmarked == false {
            return true
        }
        return visibility.isHidden(subject)
    }

    /// Runs a request and gives the posts of its response to the shared store.
    func seeding(
        _ request: () async throws -> TimelineFeedResponse<Edge>
    ) async throws -> TimelineFeedResponse<Edge> {
        let generation = visibility.interactions.beginFetch()
        let response = try await request()
        seed(response, generation: generation)
        return response
    }

    /// A cached response is older than what the store knows, so it seeds nothing.
    func seed(_ response: TimelineFeedResponse<Edge>, generation: UInt64) {
        guard !response.isCached else { return }
        for edge in response.connection?.edges ?? [] {
            if let seed = source.seed(edge) {
                visibility.interactions.seed(seed, generation: generation)
            }
        }
    }

    /// Fetches older pages while the deletion fence leaves the feed without
    /// rows, so a filtered first page cannot strand an advancing continuation
    /// behind an empty state that has no row to trigger load-more.
    func continueThroughFilteredPages() async {
        await FilteredPageContinuationPolicy.drain(
            needsContinuation: { visibleState.needsFilteredContinuation },
            cursor: { timelineState.endCursor },
            loadNext: { await loadMorePage() }
        )
    }

    func applyMoreResponse(
        _ response: TimelineFeedResponse<Edge>,
        request: TimelineRequestToken
    ) -> TimelineRequestOutcome {
        switch responseDisposition(for: response) {
        case .usable:
            guard let connection = response.connection else { return .failure(source.errorFallback) }
            let filteredEdges = timelineState.filteringDeleted(connection.edges, identity: source.identity)
            _ = timelineState.appendPage(
                filteredEdges,
                pageInfo: connection.pageInfo,
                identifier: source.identifier,
                for: request
            )
            return olderPageOutcome(.success)
        case .usableWithWarning:
            if let connection = response.connection, !connection.edges.isEmpty {
                let filteredEdges = timelineState.filteringDeleted(connection.edges, identity: source.identity)
                _ = timelineState.appendPage(
                    filteredEdges,
                    pageInfo: connection.pageInfo,
                    identifier: source.identifier,
                    for: request
                )
            }
            return .partialSuccess(TimelineRefreshWarning.localizedMessage)
        case .failure:
            return .partialSuccess(source.errorFallback)
        }
    }

    /// A stalled older page surfaces as an older-page failure. The failure
    /// stops every automatic load-more trigger and exposes Retry.
    func olderPageOutcome(_ outcome: TimelineRequestOutcome) -> TimelineRequestOutcome {
        timelineState.isOlderPaginationStalled ? .partialSuccess(source.errorFallback) : outcome
    }

    func loadNewerPage() async {
        guard let owner = refreshReplayDriver.currentOwner else { return }
        let request = refreshReplayDriver.withActiveOwner(owner) {
            timelineState.beginNewer()
        } ?? nil
        guard let request,
              let cursor = timelineState.pendingNewerCursor ?? timelineState.startCursor
        else {
            return
        }
        var outcome: TimelineRequestOutcome = .cancelled

        defer {
            finishRequestIfOwnerIsActive(request, outcome: outcome, owner: owner)
        }

        do {
            let response = try await seeding { try await source.fetchNewer(cursor) }
            guard timelineState.isCurrent(request),
                  refreshReplayDriver.isActive(owner),
                  !Task.isCancelled
            else {
                return
            }

            guard let responseOutcome = refreshReplayDriver.withActiveOwner(owner, perform: {
                applyNewerResponse(response, request: request)
            }) else {
                return
            }
            outcome = responseOutcome
        } catch {
            guard timelineState.isCurrent(request),
                  refreshReplayDriver.isActive(owner),
                  !isTimelineCancellation(error)
            else {
                return
            }
            outcome = .partialSuccess(message(for: error))
        }
    }

    func applyNewerResponse(
        _ response: TimelineFeedResponse<Edge>,
        request: TimelineRequestToken
    ) -> TimelineRequestOutcome {
        switch responseDisposition(for: response) {
        case .usable:
            guard let connection = response.connection else { return .failure(source.errorFallback) }
            mergeNewerConnection(connection, for: request)
            return .success
        case .usableWithWarning:
            if let connection = response.connection, !connection.edges.isEmpty {
                mergeNewerConnection(connection, for: request)
            }
            return .partialSuccess(TimelineRefreshWarning.localizedMessage)
        case .failure:
            return .partialSuccess(source.errorFallback)
        }
    }

    func mergeNewerConnection(
        _ connection: TimelineFeedConnection<Edge>,
        for request: TimelineRequestToken
    ) {
        let filteredEdges = timelineState.filteringDeleted(connection.edges, identity: source.identity)
        _ = timelineState.mergeNewerPage(
            filteredEdges,
            page: TimelineNewerPage(
                nextCursor: connection.pageInfo.startCursor,
                hasMoreNewer: connection.pageInfo.hasPreviousPage,
                fallbackEndCursor: connection.pageInfo.endCursor,
                receivedEdgeCount: connection.edges.count
            ),
            cursor: source.cursor,
            identifier: source.identifier,
            for: request
        )
    }

    func responseDisposition(
        for response: TimelineFeedResponse<Edge>
    ) -> TimelineResponseDisposition {
        TimelineResponsePolicy.disposition(
            hasConnection: response.connection != nil,
            incomingCount: response.connection?.edges.count ?? 0,
            hasExistingContent: !timelineState.edges.isEmpty,
            hasErrors: !response.errorMessages.isEmpty
        )
    }
}
