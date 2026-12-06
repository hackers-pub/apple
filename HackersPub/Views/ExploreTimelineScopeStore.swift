import Foundation
import Observation

struct ExploreTimelineRequest: Equatable {
    enum Operation: Equatable {
        case initial
        case older(String)
        case newer(String)
    }

    let generation: Int
    let operation: Operation
}

enum ExploreTimelinePostContentEventResult: Equatable {
    case ignored
    case applied(replay: ExploreTimelineRequest?)

    var replay: ExploreTimelineRequest? {
        guard case let .applied(replay) = self else { return nil }
        return replay
    }
}

/// Presentation state for one Explore scope. The view owns request scheduling,
/// while this store serializes work and invalidates stale completions.
@Observable
@MainActor
final class ExploreTimelineScopeStore<Edge: ExploreTimelineEdge> {
    private(set) var edges: [Edge] = []
    private(set) var hasLoadedInitial = false
    private(set) var errorMessage: String?
    private(set) var hasPreviousPage = false
    private(set) var hasNextPage = false
    private(set) var startCursor: String?
    private(set) var endCursor: String?
    private(set) var pendingNewerCursor: String?
    private var activeRequest: ExploreTimelineRequest?
    private var nextGeneration = 0
    private var refreshReplayPending = false
    private(set) var deletedPostIDs: Set<String> = []
    private(set) var deletionFenceRevision: UInt64 = 0
    private(set) var pendingPostContentReplay: ExploreTimelineRequest?
    private var requestedOlderCursors: Set<String> = []
    /// The cursor of a filtered-page continuation that started but has not
    /// resolved. A cancellation keeps it so the next appearance can resume.
    private var pendingFilteredContinuationCursor: String?

    var isLoading: Bool {
        activeRequest != nil
    }

    /// The scope shows no rows, yet an older page may still hold rows that the
    /// deletion fence did not filter.
    var needsFilteredContinuation: Bool {
        hasLoadedInitial && FilteredPageContinuationPolicy.shouldContinue(
            visibleCount: edges.count,
            hasNextPage: hasNextPage,
            nextCursor: endCursor,
            isLoading: isLoading,
            hasError: errorMessage != nil
        )
    }

    var isLoadingInitial: Bool {
        if case .initial? = activeRequest?.operation {
            return true
        }
        return false
    }

    var isLoadingOlder: Bool {
        if case .older? = activeRequest?.operation {
            return true
        }
        return false
    }

    var isLoadingNewer: Bool {
        if case .newer? = activeRequest?.operation {
            return true
        }
        return false
    }

    /// The native semantic scroll target survives Local/Global scope changes.
    var scrollPositionID: String?

    func startInitialLoadIfNeeded() -> ExploreTimelineRequest? {
        guard !hasLoadedInitial, activeRequest == nil else { return nil }
        return begin(.initial)
    }

    /// The work a scope starts when it appears: the first page once, otherwise
    /// a filtered continuation that an earlier disappearance cancelled.
    func startAppearanceLoadIfNeeded() -> ExploreTimelineRequest? {
        startInitialLoadIfNeeded() ?? resumeFilteredContinuationIfNeeded()
    }

    /// Restarts a filtered-page continuation that was cancelled before it
    /// resolved, while the scope still shows no rows and is idle. No rendered
    /// row exists to trigger load-more, so appearance resumes it. A genuinely
    /// empty server page never started a continuation and stays empty.
    func resumeFilteredContinuationIfNeeded() -> ExploreTimelineRequest? {
        guard needsFilteredContinuation,
              let endCursor,
              pendingFilteredContinuationCursor == endCursor
        else {
            return nil
        }
        return begin(.older(endCursor))
    }

    func requestRefresh() -> ExploreTimelineRequest? {
        guard activeRequest == nil else {
            refreshReplayPending = true
            return nil
        }

        return beginRefresh()
    }

    func requestOlderPage() -> ExploreTimelineRequest? {
        guard activeRequest == nil,
              let endCursor,
              hasNextPage
        else {
            return nil
        }

        return begin(.older(endCursor))
    }

    func requestNewerPage() -> ExploreTimelineRequest? {
        guard activeRequest == nil,
              let cursor = pendingNewerCursor ?? startCursor
        else {
            return nil
        }

        return begin(.newer(cursor))
    }

    func isCurrent(_ request: ExploreTimelineRequest) -> Bool {
        activeRequest == request
    }

    func resolve(
        _ request: ExploreTimelineRequest,
        with result: Result<ExploreTimelineFetchResult<Edge>, Error>
    ) -> ExploreTimelineRequest? {
        guard activeRequest == request else { return nil }
        if pendingPostContentReplay == request {
            pendingPostContentReplay = nil
        }

        activeRequest = nil

        switch result {
        case let .success(response):
            pendingFilteredContinuationCursor = nil
            apply(response, for: request.operation)
            let serverReturnedRows = !(response.page?.edges.isEmpty ?? true)
            if serverReturnedRows, !refreshReplayPending, needsFilteredContinuation, let endCursor {
                // The deletion fence filtered every row of a nonempty page. No
                // rendered row exists to trigger load-more, so the view runs
                // this continuation as the request's follow-up.
                pendingFilteredContinuationCursor = endCursor
                return begin(.older(endCursor))
            }
        case let .failure(error) where error is CancellationError:
            break
        case let .failure(error):
            pendingFilteredContinuationCursor = nil
            record(error: error)
        }

        return beginPendingRefreshReplayIfNeeded()
    }

    func applyPostContentEvent(_ event: PostContentEvent) -> ExploreTimelinePostContentEventResult {
        guard case let .postDeleted(postID) = event else { return .ignored }
        deletedPostIDs.insert(postID)

        let action = PostContentListEventRouter.route(
            event,
            host: .explore,
            rows: edges.map(\.postContentListIdentity),
            eventGeneration: nextGeneration,
            activeGeneration: nextGeneration
        )
        if case let .remove(rowIDs) = action {
            let removedRowIDs = Set(rowIDs)
            edges.removeAll { removedRowIDs.contains($0.postContentListIdentity.rowID) }
        }

        // A non-cooperative request must not restore a deleted row after its task is cancelled.
        if activeRequest != nil {
            refreshReplayPending = true
        }
        nextGeneration &+= 1
        activeRequest = nil

        let replay = beginPendingRefreshReplayIfNeeded()
        pendingPostContentReplay = replay
        deletionFenceRevision &+= 1
        return .applied(replay: replay)
    }

    func consumePendingPostContentReplay() -> ExploreTimelineRequest? {
        defer { pendingPostContentReplay = nil }
        return pendingPostContentReplay
    }

    /// Scope changes cancel the visible task. Bumping the generation makes any
    /// non-cooperative network completion a harmless stale result.
    func cancelVisibleWork() {
        activeRequest = nil
        refreshReplayPending = false
        pendingPostContentReplay = nil
        nextGeneration &+= 1
    }

    func replaceInitial(with page: ExploreTimelinePage<Edge>) {
        edges = unique(page.edges, excluding: [])
        hasPreviousPage = false
        pendingNewerCursor = nil
        hasNextPage = page.pageInfo.hasNextPage
        startCursor = page.pageInfo.startCursor
        endCursor = page.pageInfo.endCursor
        requestedOlderCursors.removeAll()
        errorMessage = nil
    }

    func appendOlder(_ page: ExploreTimelinePage<Edge>) {
        let appended = unique(page.edges, excluding: Set(edges.map(\.timelineListID)))
        edges.append(contentsOf: appended)
        if let endCursor {
            requestedOlderCursors.insert(endCursor)
        }
        let madeProgress = FilteredPageContinuationPolicy.madeProgress(
            previousCursor: endCursor,
            nextCursor: page.pageInfo.endCursor,
            insertedCount: appended.count,
            visitedCursors: requestedOlderCursors
        )
        if madeProgress {
            hasNextPage = page.pageInfo.hasNextPage
            endCursor = page.pageInfo.endCursor
        } else {
            // A page that neither adds rows nor advances cannot continue.
            hasNextPage = false
        }
        errorMessage = nil
    }

    /// - Parameter receivedEdgeCount: Edges the server returned before the
    ///   deletion fence filtered them.
    func mergeNewer(_ page: ExploreTimelinePage<Edge>, receivedEdgeCount: Int = 0) {
        guard !page.edges.isEmpty else {
            // A nonempty server page whose rows were all filtered as deleted
            // still advances the newer continuation.
            let requestedCursor = pendingNewerCursor ?? startCursor
            let advances = receivedEdgeCount > 0
                && page.pageInfo.hasPreviousPage
                && page.pageInfo.startCursor != nil
                && page.pageInfo.startCursor != requestedCursor
            pendingNewerCursor = advances ? page.pageInfo.startCursor : nil
            hasPreviousPage = advances
            return
        }

        let incoming = unique(page.edges, excluding: Set(edges.map(\.timelineListID)))
        edges = incoming + edges
        pendingNewerCursor = page.pageInfo.hasPreviousPage ? page.pageInfo.startCursor : nil
        hasPreviousPage = page.pageInfo.hasPreviousPage && page.pageInfo.startCursor != nil
        startCursor = edges.first?.cursor
        if endCursor == nil {
            endCursor = page.pageInfo.endCursor
        }
        errorMessage = nil
    }

    func record(error: Error) {
        errorMessage = error.localizedDescription
    }

    private func begin(_ operation: ExploreTimelineRequest.Operation) -> ExploreTimelineRequest {
        nextGeneration &+= 1
        let request = ExploreTimelineRequest(generation: nextGeneration, operation: operation)
        activeRequest = request
        return request
    }

    private func beginRefresh() -> ExploreTimelineRequest {
        guard let startCursor else { return begin(.initial) }

        // A local deletion can leave the timeline empty while its cursor remains valid.
        return begin(.newer(pendingNewerCursor ?? startCursor))
    }

    private func beginPendingRefreshReplayIfNeeded() -> ExploreTimelineRequest? {
        guard refreshReplayPending else { return nil }
        refreshReplayPending = false
        return beginRefresh()
    }

    private func apply(
        _ response: ExploreTimelineFetchResult<Edge>,
        for operation: ExploreTimelineRequest.Operation
    ) {
        guard let page = response.page else {
            errorMessage = response.errorMessage ?? NSLocalizedString(
                "explore.error.noData",
                comment: "Explore timeline response without data"
            )
            return
        }
        let filteredPage = filteringDeletedPosts(from: page)

        switch operation {
        case .initial:
            replaceInitial(with: filteredPage)
            hasLoadedInitial = true
        case .older:
            appendOlder(filteredPage)
        case .newer:
            mergeNewer(filteredPage, receivedEdgeCount: page.edges.count)
        }
        errorMessage = response.errorMessage
    }

    private func filteringDeletedPosts(
        from page: ExploreTimelinePage<Edge>
    ) -> ExploreTimelinePage<Edge> {
        ExploreTimelinePage(
            edges: page.edges.filter { edge in
                let identity = edge.postContentListIdentity
                guard !deletedPostIDs.contains(identity.postID) else { return false }
                return identity.displayedPostID.map { !deletedPostIDs.contains($0) } ?? true
            },
            pageInfo: page.pageInfo
        )
    }

    private func unique(_ incoming: [Edge], excluding knownIDs: Set<String>) -> [Edge] {
        var seenIDs = knownIDs
        return incoming.filter { edge in
            seenIDs.insert(edge.timelineListID).inserted
        }
    }
}

/// Forwards post-content notifications to both Explore scope stores so deletions
/// update the hidden scope as well as the currently visible scope.
@MainActor
enum ExploreTimelinePostContentSync {
    @discardableResult
    static func handleNotification(
        _ notification: Notification,
        localStore: ExploreTimelineScopeStore<some ExploreTimelineEdge>,
        globalStore: ExploreTimelineScopeStore<some ExploreTimelineEdge>
    ) -> Bool {
        guard let event = PostContentEventCenter.event(from: notification) else {
            return false
        }
        _ = localStore.applyPostContentEvent(event)
        _ = globalStore.applyPostContentEvent(event)
        return true
    }
}
