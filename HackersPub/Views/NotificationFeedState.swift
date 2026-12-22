import Foundation

/// A page from the server-ordered notification connection, newest first. Both
/// older pages and gaps continue from `endCursor`.
struct NotificationFeedPage<Item> {
    let items: [Item]
    let endCursor: String?
    let hasNextPage: Bool
}

struct NotificationGapRequest: Equatable {
    let cursor: String
    fileprivate let id: UInt64
}

/// The rows of the notification list and the gaps between them. Paging toward
/// older rows belongs to `PagedLoader`; only gaps are requested from here.
struct NotificationFeedState<Item> {
    private struct PendingGap: Equatable {
        let cursor: String
        let insertionIndex: Int
    }

    private let itemID: (Item) -> String
    private var pendingGaps: [PendingGap] = []
    private var activeGapRequestID: UInt64?
    private var lastGapRequestID: UInt64 = 0

    private(set) var items: [Item] = []

    init(id: @escaping (Item) -> String) {
        itemID = id
    }

    var isGapLoading: Bool {
        activeGapRequestID != nil
    }

    var pendingGapCursor: String? {
        pendingGaps.first?.cursor
    }

    var pendingGapInsertionIndex: Int? {
        pendingGaps.first?.insertionIndex
    }

    var hasPendingGap: Bool {
        !pendingGaps.isEmpty
    }

    mutating func reset() {
        items = []
        pendingGaps = []
        activeGapRequestID = nil
    }

    mutating func beginGapRequest() -> NotificationGapRequest? {
        guard !isGapLoading, let gap = pendingGaps.first else { return nil }
        lastGapRequestID += 1
        activeGapRequestID = lastGapRequestID
        return NotificationGapRequest(cursor: gap.cursor, id: lastGapRequestID)
    }

    /// Ends a gap request. Pass `nil` when no page arrived, which keeps the gap.
    /// Returns false when a newer first page made the request stale.
    @discardableResult
    mutating func finishGap(
        _ request: NotificationGapRequest,
        with page: NotificationFeedPage<Item>?
    ) -> Bool {
        guard activeGapRequestID == request.id else { return false }
        activeGapRequestID = nil
        if let page {
            applyGapPage(page, requestedCursor: request.cursor)
        }
        return true
    }

    /// Merges a first page and says where paging toward older rows goes on.
    /// Gaps outside the page stay open.
    mutating func applyLatest(_ page: NotificationFeedPage<Item>) -> PageResult<String>.Continuation {
        activeGapRequestID = nil

        let incoming = deduplicated(page.items)
        let previousItems = items
        let incomingIDs = Set(incoming.map(itemID))

        // A full first page with no following page is authoritative. Retaining
        // local tail rows in this case would preserve server-deleted rows.
        if !page.hasNextPage {
            items = incoming
            pendingGaps.removeAll()
            return .end
        }

        if previousItems.isEmpty {
            items = incoming
            pendingGaps.removeAll()
            return page.endCursor.map { .after($0) } ?? .end
        }

        // Incoming order is server order. Removing all incoming identities
        // first replaces stale aggregate payloads and moves them to the
        // correct order before retaining older known rows.
        items = incoming + previousItems.filter { !incomingIDs.contains(itemID($0)) }

        // A first-page overlap is not enough to prove continuity: an aggregate
        // may have moved to the top while unseen rows still follow the page.
        // Only an existing final item closes gaps above it; unfilled gaps below
        // the matched row remain pending with updated insertion indices.
        let matchedPreviousIndex = incoming.last.flatMap { last in
            previousItems.firstIndex(where: { itemID($0) == itemID(last) })
        }

        var updatedGaps: [PendingGap] = []
        updatedGaps.reserveCapacity(pendingGaps.count + 1)

        if matchedPreviousIndex == nil,
           !incoming.isEmpty,
           let endCursor = page.endCursor
        {
            updatedGaps.append(PendingGap(cursor: endCursor, insertionIndex: incoming.count))
        }

        for gap in pendingGaps {
            if let matchedPreviousIndex, matchedPreviousIndex >= gap.insertionIndex {
                continue
            }
            let boundedGapIndex = min(max(0, gap.insertionIndex), previousItems.count)
            let survivingBeforeGap = previousItems.prefix(boundedGapIndex).reduce(into: 0) { count, item in
                if !incomingIDs.contains(itemID(item)) {
                    count += 1
                }
            }
            updatedGaps.append(
                PendingGap(cursor: gap.cursor, insertionIndex: incoming.count + survivingBeforeGap)
            )
        }

        pendingGaps = updatedGaps
        return .unchanged
    }

    /// Appends an older page and returns how many of its rows are new.
    mutating func appendOlder(_ page: NotificationFeedPage<Item>) -> Int {
        let incoming = deduplicated(page.items)
        let replacements = Dictionary(uniqueKeysWithValues: incoming.map { (itemID($0), $0) })
        let knownIDs = Set(items.map(itemID))
        items = items.map { replacements[itemID($0)] ?? $0 }
        let newItems = incoming.filter { !knownIDs.contains(itemID($0)) }
        items += newItems
        return newItems.count
    }

    private mutating func applyGapPage(
        _ page: NotificationFeedPage<Item>,
        requestedCursor: String?
    ) {
        guard let activeGap = pendingGaps.first else {
            return
        }

        let incoming = deduplicated(page.items)
        guard !incoming.isEmpty else {
            pendingGaps.removeFirst()
            return
        }

        let incomingIDs = Set(incoming.map(itemID))
        let existingItems = items
        let boundedIndex = min(max(0, activeGap.insertionIndex), existingItems.count)
        let removedBeforeInsertion = existingItems.prefix(boundedIndex).reduce(into: 0) { count, item in
            if incomingIDs.contains(itemID(item)) {
                count += 1
            }
        }
        let adjustedInsertionIndex = max(0, boundedIndex - removedBeforeInsertion)

        var merged = existingItems.filter { !incomingIDs.contains(itemID($0)) }
        let insertionPoint = min(adjustedInsertionIndex, merged.count)
        merged.insert(contentsOf: incoming, at: insertionPoint)
        items = merged

        // FUN-4: the gap is bridged only when the page tail reaches a row at or
        // below the active gap. A tail matching a row above the gap (for example
        // an aggregate that the server moved down) does not close the gap.
        let matchedExistingIndex = incoming.last.flatMap { last -> Int? in
            guard let index = existingItems.firstIndex(where: { itemID($0) == itemID(last) }),
                  index >= boundedIndex else {
                return nil
            }
            return index
        }
        let connectsToKnownRows = matchedExistingIndex != nil
        let nextCursor = page.endCursor
        let shouldContinueGap = page.hasNextPage && !connectsToKnownRows && nextCursor != requestedCursor

        var updatedGaps: [PendingGap] = []
        updatedGaps.reserveCapacity(pendingGaps.count)

        if shouldContinueGap, let nextCursor {
            updatedGaps.append(
                PendingGap(cursor: nextCursor, insertionIndex: insertionPoint + incoming.count)
            )
        }

        for subsequentGap in pendingGaps.dropFirst() {
            if let matchedExistingIndex, matchedExistingIndex >= subsequentGap.insertionIndex {
                continue
            }
            let boundedGapIndex = min(max(0, subsequentGap.insertionIndex), existingItems.count)
            let removedBeforeGap = existingItems.prefix(boundedGapIndex).reduce(into: 0) { count, item in
                if incomingIDs.contains(itemID(item)) {
                    count += 1
                }
            }
            let shiftedIndex = min(
                merged.count,
                max(0, boundedGapIndex - removedBeforeGap) + incoming.count
            )
            updatedGaps.append(PendingGap(cursor: subsequentGap.cursor, insertionIndex: shiftedIndex))
        }

        pendingGaps = updatedGaps
    }

    private func deduplicated(_ candidates: [Item]) -> [Item] {
        var seen = Set<String>()
        return candidates.filter { seen.insert(itemID($0)).inserted }
    }
}
