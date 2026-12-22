import Foundation
import Observation

struct RowsPage<Row> {
    let rows: [Row]
    let endCursor: String?
    let hasNextPage: Bool
    /// Runs when the page is accepted, for state that came with it.
    var accept: @MainActor () -> Void = {}
}

/// The rows of one forward-paged list, together with the loader that fetches
/// them. For lists without rows that can appear above a gap.
@MainActor
@Observable
final class PagedRows<Row> {
    typealias Fetch = @MainActor (_ cursor: String?) async throws -> RowsPage<Row>

    private(set) var rows: [Row]
    @ObservationIgnored private let id: (Row) -> String
    @ObservationIgnored private let context: ErrorContext
    @ObservationIgnored private let mergesRefresh: Bool
    @ObservationIgnored private let fetch: Fetch
    @ObservationIgnored private(set) lazy var loader = PagedLoader<String>(context: context) {
        [weak self] request in
        guard let self else { throw CancellationError() }
        return try await loadPage(request)
    }

    /// - Parameter mergesRefresh: Whether a refresh keeps the rows below the
    ///   first page. Only for lists ordered by date.
    init(
        context: ErrorContext,
        initialRows: [Row] = [],
        mergesRefresh: Bool,
        id: @escaping (Row) -> String,
        fetch: @escaping Fetch
    ) {
        self.context = context
        self.mergesRefresh = mergesRefresh
        self.id = id
        self.fetch = fetch
        rows = initialRows
    }

    func loadIfNeeded() async {
        guard !loader.hasLoaded else { return }
        await loader.refresh()
    }

    func refresh() async {
        await loader.refresh()
    }

    func reset() {
        loader.reset()
        rows = []
    }

    private func loadPage(_ request: PageRequest<String>) async throws -> PageResult<String> {
        switch request {
        case .first:
            let page = try await fetch(nil)
            if let merged = mergedRows(with: page) {
                return PageResult(continuation: .unchanged) { [weak self] in
                    self?.accept(page, rows: merged) ?? .init(inserted: 0, total: 0)
                }
            }
            return PageResult(next: page.endCursor, hasMore: page.hasNextPage) { [weak self] in
                guard let self else { return .init(inserted: 0, total: 0) }
                return accept(page, rows: unique(page.rows))
            }
        case let .after(cursor):
            let page = try await fetch(cursor)
            return PageResult(next: page.endCursor, hasMore: page.hasNextPage) { [weak self] in
                guard let self else { return .init(inserted: 0, total: 0) }
                return accept(page, rows: unique(rows + page.rows))
            }
        }
    }

    private func accept(_ page: RowsPage<Row>, rows newRows: [Row]) -> PageResult<String>.RowChange {
        let inserted = max(0, newRows.count - rows.count)
        rows = newRows
        page.accept()
        return .init(inserted: inserted, total: rows.count)
    }

    /// The first page followed by the loaded rows below it, or `nil` when the
    /// page has to replace them: it is the whole list, or nothing connects it to
    /// the loaded rows and there would be a hole.
    private func mergedRows(with page: RowsPage<Row>) -> [Row]? {
        guard mergesRefresh, loader.hasLoaded, page.hasNextPage else { return nil }
        let pageIDs = Set(page.rows.map(id))
        // Rows above the last match that the page lacks no longer exist.
        guard let lastMatch = rows.lastIndex(where: { pageIDs.contains(id($0)) }) else { return nil }
        return unique(page.rows + rows[(lastMatch + 1)...])
    }

    private func unique(_ rows: [Row]) -> [Row] {
        var seen: Set<String> = []
        return rows.filter { seen.insert(id($0)).inserted }
    }
}
