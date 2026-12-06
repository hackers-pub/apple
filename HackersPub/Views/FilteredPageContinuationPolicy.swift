import Foundation

/// Shared continuation rules for feeds whose deletion fence can filter every
/// row out of a nonempty server page.
///
/// A feed keeps fetching older pages on its own only while it displays zero
/// rows, is idle without an error, and still holds a next-page cursor. Each
/// fetch must make progress: insert a row or move to a cursor the feed has not
/// requested before. A fetch that does neither ends the automatic run, so the
/// empty state appears only after the continuation is exhausted or stalls.
enum FilteredPageContinuationPolicy {
    /// Whether an older page moved the feed forward.
    static func madeProgress(
        previousCursor: String?,
        nextCursor: String?,
        insertedCount: Int,
        visitedCursors: Set<String> = []
    ) -> Bool {
        if insertedCount > 0 {
            return true
        }
        guard let nextCursor else { return false }
        return nextCursor != previousCursor && !visitedCursors.contains(nextCursor)
    }

    /// Whether a feed that shows `visibleCount` rows should fetch its next page
    /// without waiting for a rendered row to appear.
    static func shouldContinue(
        visibleCount: Int,
        hasNextPage: Bool,
        nextCursor: String?,
        isLoading: Bool,
        hasError: Bool
    ) -> Bool {
        visibleCount == 0 && hasNextPage && nextCursor != nil && !isLoading && !hasError
    }

    /// Loads pages while `needsContinuation` holds. The run stops when the task is
    /// cancelled, when a load leaves the cursor unchanged, or when the cursor
    /// returns to one this run already requested.
    ///
    /// - Returns: The number of loads this run started.
    @MainActor
    @discardableResult
    static func drain(
        needsContinuation: () -> Bool,
        cursor: () -> String?,
        loadNext: () async -> Void
    ) async -> Int {
        var requestedCursors = Set<String>()
        var loadCount = 0

        while !Task.isCancelled, needsContinuation() {
            guard let requestedCursor = cursor(),
                  requestedCursors.insert(requestedCursor).inserted
            else {
                break
            }

            await loadNext()
            loadCount += 1
            guard cursor() != requestedCursor else { break }
        }

        return loadCount
    }

    /// Runs a feed's work for one appearance. Only the initial fetch is gated
    /// on `shouldLoadInitial`. A pending filtered continuation resumes on every
    /// appearance: when navigation cancels it after a filtered first page, the
    /// feed shows zero rows, so no rendered row exists to trigger load-more and
    /// only the next appearance can restart it. The continuation's own rule
    /// decides whether it has work, so a feed with rows or no cursor stays idle.
    @MainActor
    static func runOnAppearance(
        shouldLoadInitial: Bool,
        loadInitial: () async -> Void,
        continueThroughFilteredPages: () async -> Void
    ) async {
        if shouldLoadInitial {
            await loadInitial()
        }
        guard !Task.isCancelled else { return }
        await continueThroughFilteredPages()
    }
}

extension TimelineState {
    /// The feed shows no rows, yet an older page may still hold displayable rows.
    var needsFilteredContinuation: Bool {
        FilteredPageContinuationPolicy.shouldContinue(
            visibleCount: edges.count,
            hasNextPage: hasNextPage,
            nextCursor: endCursor,
            isLoading: isLoading,
            hasError: errorMessage != nil
        )
    }
}
