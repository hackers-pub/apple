import Foundation
import Observation

enum PageRequest<Cursor: Hashable & Sendable>: Hashable, Sendable {
    case first
    case after(Cursor)
}

/// A fetched page. Fetching must not touch the rows: `apply` does, and the
/// loader calls it only while the request still owns the list.
struct PageResult<Cursor: Hashable & Sendable>: Sendable {
    struct RowChange: Equatable, Sendable {
        /// Rows that were not in the list before.
        let inserted: Int
        /// Rows in the list now.
        let total: Int
    }

    enum Continuation: Equatable, Sendable {
        case after(Cursor)
        case end
        /// Paging goes on from where it was, for a refresh that merges the first
        /// page into rows that are already loaded.
        case unchanged
    }

    let continuation: Continuation
    let apply: @MainActor () -> RowChange

    init(continuation: Continuation, apply: @escaping @MainActor () -> RowChange) {
        self.continuation = continuation
        self.apply = apply
    }

    init(next: Cursor?, hasMore: Bool, apply: @escaping @MainActor () -> RowChange) {
        if hasMore, let next {
            continuation = .after(next)
        } else {
            continuation = .end
        }
        self.apply = apply
    }
}

/// Owns the requests of one forward-paged list. The caller owns the rows.
///
/// At most one request runs. A refresh takes over from a page request, whose
/// late response is dropped and whose page is requested again afterwards.
@MainActor
@Observable
final class PagedLoader<Cursor: Hashable & Sendable> {
    enum Phase: Equatable {
        case idle
        case loading(PageRequest<Cursor>)
        case failed(PageRequest<Cursor>, UserFacingError)
        /// Several pages in a row added nothing, so loading waits for `retry()`.
        case paused(PageRequest<Cursor>)
        case exhausted
    }

    typealias Load = @MainActor (PageRequest<Cursor>) async throws -> PageResult<Cursor>

    private enum Position: Equatable {
        case notLoaded
        case after(Cursor)
        case end
    }

    private struct ActiveRequest {
        let id: UInt64
        let request: PageRequest<Cursor>
        let task: Task<Void, Never>
    }

    private(set) var phase: Phase = .idle
    /// The last refresh's failure. It outlives later page loads, so a banner can
    /// show it while the footer reports paging.
    private(set) var refreshError: UserFacingError?
    /// Whether a first page has arrived since the last reset.
    private(set) var hasLoaded = false
    /// Changes whenever a request ends, so a trigger view can be rebuilt.
    private(set) var finishedRequestCount = 0

    @ObservationIgnored private let context: ErrorContext
    @ObservationIgnored private let maximumEmptyPages: Int
    @ObservationIgnored private let load: Load
    @ObservationIgnored private var active: ActiveRequest?
    /// Numbers requests from 1, so it is also how many have started.
    @ObservationIgnored private(set) var lastRequestID: UInt64 = 0
    @ObservationIgnored private var position = Position.notLoaded
    @ObservationIgnored private var pageFailure: (cursor: Cursor, error: UserFacingError)?
    @ObservationIgnored private var hasPendingDemand = false
    @ObservationIgnored private var emptyPageCount = 0

    init(context: ErrorContext, maximumEmptyPages: Int = 5, load: @escaping Load) {
        self.context = context
        self.maximumEmptyPages = maximumEmptyPages
        self.load = load
    }

    /// Reports that the end of the list is on screen. Demand raised during a
    /// refresh is served when the refresh ends.
    func lastRowAppeared() {
        if let active {
            // A running page request already serves this demand.
            if active.request == .first {
                hasPendingDemand = true
            }
            return
        }
        guard pageFailure == nil, !isPaused, case let .after(cursor) = position else { return }
        start(.after(cursor))
    }

    /// Repeats the request that failed or paused.
    func retry() {
        switch phase {
        case let .failed(request, _):
            start(request)
        case let .paused(request):
            emptyPageCount = 0
            start(request)
        case .idle, .loading, .exhausted:
            break
        }
    }

    /// Loads the first page. A refresh that is already running is joined. The
    /// request outlives a cancelled caller, such as a view that went away.
    func refresh() async {
        if let active {
            if active.request == .first {
                await active.task.value
                return
            }
            active.task.cancel()
            hasPendingDemand = true
        }
        await start(.first).value
    }

    /// Forgets everything, for a new account or a new query.
    func reset() {
        active?.task.cancel()
        active = nil
        position = .notLoaded
        pageFailure = nil
        hasPendingDemand = false
        emptyPageCount = 0
        refreshError = nil
        hasLoaded = false
        updatePhase()
    }

    @discardableResult
    private func start(_ request: PageRequest<Cursor>) -> Task<Void, Never> {
        lastRequestID += 1
        let id = lastRequestID
        if case .after = request {
            pageFailure = nil
        }
        let task = Task {
            let result: Result<PageResult<Cursor>, any Error>
            do {
                result = try await .success(load(request))
            } catch {
                result = .failure(error)
            }
            finish(id, with: result)
        }
        active = ActiveRequest(id: id, request: request, task: task)
        updatePhase()
        return task
    }

    private func finish(_ id: UInt64, with result: Result<PageResult<Cursor>, any Error>) {
        guard let active, active.id == id else { return }
        self.active = nil

        switch result {
        case let .success(page):
            succeed(active.request, with: page)
        case let .failure(error):
            fail(active.request, with: UserFacingErrorMapper.map(error, context: context))
        }

        finishedRequestCount += 1
        // `apply` may have started a request of its own.
        guard self.active == nil else { return }
        continueIfNeeded()
        updatePhase()
    }

    private func succeed(_ request: PageRequest<Cursor>, with page: PageResult<Cursor>) {
        switch page.continuation {
        case let .after(cursor): position = .after(cursor)
        case .end: position = .end
        case .unchanged: if position == .notLoaded { position = .end }
        }

        let addedNothing: Bool
        switch request {
        case .first:
            refreshError = nil
            hasLoaded = true
            if pageFailure != nil || isPaused {
                hasPendingDemand = true
            }
            pageFailure = nil
            emptyPageCount = 0
            addedNothing = page.apply().total == 0
        case let .after(cursor):
            addedNothing = page.apply().inserted == 0
            if addedNothing, position == .after(cursor) {
                // The same empty page would come back forever.
                position = .end
            }
        }

        if addedNothing {
            // The last row did not change, so nothing on screen asks again.
            emptyPageCount += 1
            hasPendingDemand = true
        } else {
            emptyPageCount = 0
        }
    }

    private func fail(_ request: PageRequest<Cursor>, with error: UserFacingError) {
        switch request {
        case .first:
            refreshError = error
        case let .after(cursor):
            pageFailure = (cursor, error)
            hasPendingDemand = false
        }
    }

    private func continueIfNeeded() {
        guard hasPendingDemand else { return }
        hasPendingDemand = false
        guard pageFailure == nil, !isPaused, case let .after(cursor) = position else { return }
        start(.after(cursor))
    }

    private var isPaused: Bool {
        emptyPageCount >= maximumEmptyPages
    }

    private func updatePhase() {
        let newPhase = currentPhase()
        if phase != newPhase {
            phase = newPhase
        }
    }

    private func currentPhase() -> Phase {
        if let active {
            return .loading(active.request)
        }
        if let pageFailure {
            return .failed(.after(pageFailure.cursor), pageFailure.error)
        }
        if isPaused, case let .after(cursor) = position {
            return .paused(.after(cursor))
        }
        if let refreshError {
            return .failed(.first, refreshError)
        }
        switch position {
        case .notLoaded, .after:
            return .idle
        case .end:
            return .exhausted
        }
    }
}
