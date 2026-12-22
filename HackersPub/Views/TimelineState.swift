enum TimelineRequestKind: Equatable, Sendable {
    case initial
    case refresh
    case newer
    case older
}

struct TimelineRequestToken: Equatable, Sendable {
    fileprivate let generation: Int
    fileprivate let kind: TimelineRequestKind
}

enum TimelineRequestOutcome: Equatable, Sendable {
    case success
    case partialSuccess(String)
    case failure(String)
    case cancelled
}

struct TimelinePageInfo: Equatable, Sendable {
    let hasPreviousPage: Bool
    let hasNextPage: Bool
    let startCursor: String?
    let endCursor: String?
}

struct TimelineNewerPage: Equatable, Sendable {
    let nextCursor: String?
    let hasMoreNewer: Bool
    let fallbackEndCursor: String?
    /// Edges the server returned before the deletion fence filtered them.
    /// A nonempty server page whose rows were all filtered still carries
    /// valid continuation state.
    var receivedEdgeCount = 0
}

enum TimelineMergePolicy {
    static func unique<Element>(
        _ items: [Element],
        identifier: (Element) -> String
    ) -> [Element] {
        var identifiers = Set<String>()

        return items.filter { item in
            identifiers.insert(identifier(item)).inserted
        }
    }

    static func prepending<Element>(
        _ incoming: [Element],
        to existing: [Element],
        identifier: (Element) -> String
    ) -> [Element] {
        let uniqueIncoming = unique(incoming, identifier: identifier)
        let incomingIdentifiers = Set(uniqueIncoming.map(identifier))
        let retainedExisting = unique(existing, identifier: identifier)
            .filter { !incomingIdentifiers.contains(identifier($0)) }

        return uniqueIncoming + retainedExisting
    }

    static func append<Element>(
        _ incoming: [Element],
        to existing: inout [Element],
        identifier: (Element) -> String
    ) {
        var identifiers = Set<String>()
        var retainedCount = 0

        for index in existing.indices {
            let item = existing[index]
            guard identifiers.insert(identifier(item)).inserted else { continue }

            if retainedCount != index {
                existing[retainedCount] = item
            }
            retainedCount += 1
        }
        if retainedCount < existing.count {
            existing.removeSubrange(retainedCount...)
        }

        for item in incoming where identifiers.insert(identifier(item)).inserted {
            existing.append(item)
        }
    }

    static func refreshing<Element>(
        _ incoming: [Element],
        to existing: [Element],
        identifier: (Element) -> String
    ) -> [Element] {
        prepending(incoming, to: existing, identifier: identifier)
    }
}

struct TimelineState<Edge> {
    private(set) var edges: [Edge] = []
    private(set) var hasLoadedInitial = false
    private(set) var isInitialLoading = false
    private(set) var isRefreshing = false
    private(set) var isLoadingNewer = false
    private(set) var isLoadingMore = false
    private(set) var errorMessage: String?
    private(set) var failedRequestKind: TimelineRequestKind?
    private(set) var deletedPostIDs: Set<String> = []
    private(set) var hasPreviousPage = false
    private(set) var hasNextPage = false
    private(set) var startCursor: String?
    private(set) var endCursor: String?
    private(set) var pendingNewerCursor: String?
    /// The last older page made no progress while more pages remained; automatic
    /// load-more waits for Retry or a fresh first page.
    private(set) var isOlderPaginationStalled = false

    private var nextGeneration = 0
    private var activeRequest: TimelineRequestToken?
    private var requestedOlderCursors: Set<String> = []

    var isLoading: Bool {
        isInitialLoading || isRefreshing || isLoadingNewer || isLoadingMore
    }

    var shouldLoadInitial: Bool {
        !hasLoadedInitial && !isLoading
    }

    var canLoadNewer: Bool {
        hasPreviousPage && (pendingNewerCursor ?? startCursor) != nil && !isLoading
    }

    var canLoadMore: Bool {
        hasNextPage && endCursor != nil && !isLoading
    }

    mutating func beginInitial() -> TimelineRequestToken? {
        guard shouldLoadInitial else { return nil }
        return start(.initial)
    }

    mutating func beginRefresh() -> TimelineRequestToken? {
        guard !isLoading else { return nil }
        return start(.refresh)
    }

    mutating func beginNewer() -> TimelineRequestToken? {
        guard canLoadNewer else { return nil }
        return start(.newer)
    }

    mutating func beginMore() -> TimelineRequestToken? {
        guard canLoadMore else { return nil }
        return start(.older)
    }

    func isCurrent(_ request: TimelineRequestToken) -> Bool {
        activeRequest == request
    }

    mutating func discardStaleRequestForNewOwner() {
        guard let activeRequest else { return }

        self.activeRequest = nil
        setLoading(false, for: activeRequest.kind)
        errorMessage = nil
        failedRequestKind = nil
    }

    @discardableResult
    mutating func finish(
        _ request: TimelineRequestToken,
        outcome: TimelineRequestOutcome
    ) -> Bool {
        guard isCurrent(request) else { return false }

        activeRequest = nil
        setLoading(false, for: request.kind)

        switch outcome {
        case .success:
            if request.kind == .initial {
                hasLoadedInitial = true
            }
            errorMessage = nil
            failedRequestKind = nil
        case let .partialSuccess(message):
            if request.kind == .initial {
                hasLoadedInitial = true
            }
            errorMessage = message
            failedRequestKind = request.kind
        case let .failure(message):
            errorMessage = message
            failedRequestKind = request.kind
        case .cancelled:
            errorMessage = nil
            failedRequestKind = nil
        }

        return true
    }

    @discardableResult
    mutating func applyRefreshSnapshot(
        _ snapshot: TimelineRefreshSnapshot<Edge>,
        identifier: (Edge) -> String,
        for request: TimelineRequestToken
    ) -> Bool {
        guard isCurrent(request) else { return false }

        if !snapshot.isPartial {
            edges = TimelineMergePolicy.unique(snapshot.edges, identifier: identifier)
            applyFirstPageInfo(snapshot.pageInfo)
        } else {
            let hasEstablishedExtent = !edges.isEmpty
                || startCursor != nil
                || endCursor != nil
                || hasNextPage
            edges = TimelineMergePolicy.refreshing(snapshot.edges, to: edges, identifier: identifier)
            if !hasEstablishedExtent {
                applyFirstPageInfo(snapshot.pageInfo)
            }
        }
        return true
    }

    /// Applies a complete first page. Loaded rows below it stay, so the reader
    /// keeps their place, and rows inside its range that it lacks are dropped.
    /// If nothing connects the page to the loaded rows, it replaces them, because
    /// posts would be missing in between.
    @discardableResult
    mutating func mergeFirstPage(
        _ incoming: [Edge],
        pageInfo: TimelinePageInfo,
        identifier: (Edge) -> String,
        cursor: (Edge) -> String,
        for request: TimelineRequestToken
    ) -> Bool {
        guard isCurrent(request) else { return false }

        let page = TimelineMergePolicy.unique(incoming, identifier: identifier)
        let rowsBelow = pageInfo.hasNextPage ? loadedRows(below: page, identifier: identifier, cursor: cursor) : []
        edges = page + rowsBelow
        if rowsBelow.isEmpty {
            applyFirstPageInfo(pageInfo)
        } else {
            hasPreviousPage = pageInfo.hasPreviousPage && pageInfo.startCursor != nil
            pendingNewerCursor = nil
            startCursor = pageInfo.startCursor
            isOlderPaginationStalled = false
        }
        return true
    }

    private func loadedRows(
        below page: [Edge],
        identifier: (Edge) -> String,
        cursor: (Edge) -> String
    ) -> [Edge] {
        let loadedIndices = Dictionary(
            edges.enumerated().map { (identifier($1), $0) },
            uniquingKeysWith: { first, _ in first }
        )
        // A row whose cursor changed moved up, for example after another boost,
        // so its old position says nothing about where the page ends.
        let lastMatchingRow = page.last { row in
            loadedIndices[identifier(row)].map { cursor(edges[$0]) == cursor(row) } ?? false
        }
        guard let lastMatch = lastMatchingRow.flatMap({ loadedIndices[identifier($0)] }) else { return [] }
        let pageIDs = Set(page.map(identifier))
        return edges[(lastMatch + 1)...].filter { !pageIDs.contains(identifier($0)) }
    }

    @discardableResult
    mutating func appendPage(
        _ incoming: [Edge],
        pageInfo: TimelinePageInfo,
        identifier: (Edge) -> String,
        for request: TimelineRequestToken
    ) -> Bool {
        guard isCurrent(request) else { return false }

        let previousEndCursor = endCursor
        let previousCount = edges.count
        TimelineMergePolicy.append(incoming, to: &edges, identifier: identifier)
        let insertedCount = max(0, edges.count - previousCount)
        if let previousEndCursor {
            requestedOlderCursors.insert(previousEndCursor)
        }

        let madeProgress = FilteredPageContinuationPolicy.madeProgress(
            previousCursor: previousEndCursor,
            nextCursor: pageInfo.endCursor,
            insertedCount: insertedCount,
            visitedCursors: requestedOlderCursors
        )
        guard madeProgress || !pageInfo.hasNextPage else {
            // Keep the cursor so an explicit retry can request it again.
            isOlderPaginationStalled = true
            return true
        }

        isOlderPaginationStalled = false
        hasNextPage = pageInfo.hasNextPage
        endCursor = pageInfo.endCursor
        return true
    }

    mutating func removeEdges(
        withIdentifiers identifiers: Set<String>,
        identifier: (Edge) -> String
    ) {
        edges.removeAll { identifiers.contains(identifier($0)) }
    }

    mutating func removeEdges(where shouldRemove: (Edge) -> Bool) {
        edges.removeAll(where: shouldRemove)
    }

    mutating func recordDeletedPost(id: String) {
        deletedPostIDs.insert(id)
    }

    func filteringDeleted(
        _ incoming: [Edge],
        identity: (Edge) -> PostListItemIdentity
    ) -> [Edge] {
        guard !deletedPostIDs.isEmpty else { return incoming }
        return incoming.filter { edge in
            let rowIdentity = identity(edge)
            guard !deletedPostIDs.contains(rowIdentity.postID) else { return false }
            return rowIdentity.displayedPostID.map { !deletedPostIDs.contains($0) } ?? true
        }
    }

    @discardableResult
    mutating func mergeNewerPage(
        _ incoming: [Edge],
        page: TimelineNewerPage,
        cursor: (Edge) -> String,
        identifier: (Edge) -> String,
        for request: TimelineRequestToken
    ) -> Bool {
        guard isCurrent(request) else { return false }

        guard !incoming.isEmpty else {
            // A nonempty server page whose rows were all filtered as deleted
            // still advances the newer continuation.
            let requestedCursor = pendingNewerCursor ?? startCursor
            let advances = page.receivedEdgeCount > 0
                && page.hasMoreNewer
                && page.nextCursor != nil
                && page.nextCursor != requestedCursor
            pendingNewerCursor = advances ? page.nextCursor : nil
            hasPreviousPage = advances
            return true
        }

        edges = TimelineMergePolicy.prepending(incoming, to: edges, identifier: identifier)
        pendingNewerCursor = page.hasMoreNewer ? page.nextCursor : nil
        hasPreviousPage = page.hasMoreNewer && page.nextCursor != nil
        startCursor = edges.first.map(cursor)

        if endCursor == nil {
            endCursor = page.fallbackEndCursor
        }

        return true
    }

    private mutating func start(_ kind: TimelineRequestKind) -> TimelineRequestToken {
        nextGeneration += 1
        let request = TimelineRequestToken(
            generation: nextGeneration,
            kind: kind
        )

        activeRequest = request
        errorMessage = nil
        failedRequestKind = nil
        if kind == .older {
            isOlderPaginationStalled = false
        }
        setLoading(true, for: kind)
        return request
    }

    private mutating func setLoading(_ isLoading: Bool, for kind: TimelineRequestKind) {
        switch kind {
        case .initial:
            isInitialLoading = isLoading
        case .refresh:
            isRefreshing = isLoading
        case .newer:
            isLoadingNewer = isLoading
        case .older:
            isLoadingMore = isLoading
        }
    }

    private mutating func applyFirstPageInfo(_ pageInfo: TimelinePageInfo) {
        hasPreviousPage = pageInfo.hasPreviousPage && pageInfo.startCursor != nil
        pendingNewerCursor = nil
        hasNextPage = pageInfo.hasNextPage
        startCursor = pageInfo.startCursor
        endCursor = pageInfo.endCursor
        isOlderPaginationStalled = false
        requestedOlderCursors.removeAll()
    }
}
