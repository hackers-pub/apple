import Foundation
import Observation

enum SearchResultSection: Hashable {
    case accounts
    case relatedAccounts
    case posts
}

private enum SearchRequestIntent: Equatable {
    case automatic
    case explicit
}

typealias SearchSuccessfulExplicitSearch = @MainActor (String) -> Void

struct SearchResults {
    var directActors: [SearchResultType] = []
    var relatedActors: [SearchResultType] = []
    var posts: [SearchResultType] = []
    var sectionFailures: [SearchResultSection: String] = [:]
    var errorMessage: String?
    /// `nil` when there are no more posts.
    var nextPostsCursor: String?

    var isEmpty: Bool {
        directActors.isEmpty && relatedActors.isEmpty && posts.isEmpty
    }

    var failureMessage: String? {
        errorMessage
            ?? sectionFailures[.posts]
            ?? sectionFailures[.accounts]
            ?? sectionFailures[.relatedAccounts]
    }
}

typealias SearchSessionRequest = @MainActor (String) async throws -> SearchResults
typealias SearchMorePostsRequest = @MainActor (_ query: String, _ cursor: String) async throws -> SearchPostPage

struct SearchSubmitRequest: Equatable {
    let id: Int
    let query: String
}

struct SearchRouterRequestCoordinator {
    private var handledRequestIDs: Set<UUID> = []
    private var suppressedAutomaticQueries: Set<String> = []

    mutating func handle(
        _ request: SearchRequest?,
        currentQuery: String,
        applyQuery: (String) -> Void,
        submit: (String) -> Void
    ) -> Bool {
        guard let request, handledRequestIDs.insert(request.id).inserted else { return false }
        let query = normalized(request.query)
        if currentQuery != query {
            suppressedAutomaticQueries.insert(query)
            applyQuery(query)
        }
        submit(query)
        return true
    }

    @discardableResult
    mutating func handleAutomaticInput(
        _ input: String,
        currentQuery: String,
        submit: (String) -> Void
    ) -> Bool {
        guard shouldSubmitAutomaticInput(input, currentQuery: currentQuery) else { return false }
        submit(input)
        return true
    }

    mutating func shouldSubmitAutomaticInput(_ input: String, currentQuery: String) -> Bool {
        let query = normalized(input)
        let current = normalized(currentQuery)

        suppressedAutomaticQueries = Set(suppressedAutomaticQueries.filter { $0 == current })

        guard query == current else { return false }
        return suppressedAutomaticQueries.remove(query) == nil
    }

    private func normalized(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

@Observable
@MainActor
final class SearchSession {
    @ObservationIgnored private let request: SearchSessionRequest
    @ObservationIgnored private let morePosts: SearchMorePostsRequest
    @ObservationIgnored private let debounce: Duration
    @ObservationIgnored private let onSuccessfulExplicitSearch: SearchSuccessfulExplicitSearch
    @ObservationIgnored private var currentDelay = Duration.zero
    @ObservationIgnored private var currentIntent: SearchRequestIntent = .automatic
    @ObservationIgnored private var inputQueryToIgnoreAfterRecentSelection: String?
    /// The first page is the whole search; later pages hold only posts. Starting
    /// another search resets it, which drops late responses.
    @ObservationIgnored private(set) lazy var loader = PagedLoader<String>(context: .search) { [weak self] page in
        guard let self else { throw CancellationError() }
        return switch page {
        case .first: try await search()
        case let .after(cursor): try await loadPosts(after: cursor)
        }
    }

    private(set) var currentQuery = ""
    private(set) var results = SearchResults()

    var isLoading: Bool {
        loader.phase == .loading(.first)
    }

    var errorMessage: String? {
        loader.refreshError?.localizedDescription ?? results.errorMessage
    }

    var directActors: [SearchResultType] {
        results.directActors
    }

    var relatedActors: [SearchResultType] {
        results.relatedActors
    }

    var posts: [SearchResultType] {
        results.posts
    }

    var failureMessage: String? {
        errorMessage ?? results.failureMessage
    }

    init(
        request: @escaping SearchSessionRequest,
        morePosts: @escaping SearchMorePostsRequest = { _, _ in SearchPostPage(matches: []) },
        debounce: Duration = .milliseconds(500),
        onSuccessfulExplicitSearch: @escaping SearchSuccessfulExplicitSearch = { _ in }
    ) {
        self.request = request
        self.morePosts = morePosts
        self.debounce = debounce
        self.onSuccessfulExplicitSearch = onSuccessfulExplicitSearch
    }

    func inputChanged(_ rawQuery: String) {
        let query = normalizedQuery(rawQuery)
        if inputQueryToIgnoreAfterRecentSelection == query {
            inputQueryToIgnoreAfterRecentSelection = nil
            return
        }
        inputQueryToIgnoreAfterRecentSelection = nil
        start(query, delay: debounce, intent: .automatic)
    }

    func submit(_ rawQuery: String) {
        start(rawQuery, delay: .zero, intent: .explicit)
    }

    func selectRecent(_ rawQuery: String) {
        let query = normalizedQuery(rawQuery)
        inputQueryToIgnoreAfterRecentSelection = query
        start(query, delay: .zero, intent: .explicit)
    }

    func retry() {
        guard !currentQuery.isEmpty else { return }
        start(currentQuery, delay: .zero, intent: currentIntent)
    }

    /// Finished results stay, with every loaded page, so that coming back from a
    /// post does not lose the reader's place.
    func viewDidAppear(query rawQuery: String) {
        let query = normalizedQuery(rawQuery)
        guard !query.isEmpty else { return }
        let isCurrent = isLoading || (loader.hasLoaded && loader.refreshError == nil)
        guard query != currentQuery || !isCurrent else { return }
        start(query, delay: debounce, intent: .automatic)
    }

    func viewDidDisappear() {
        if isLoading {
            loader.reset()
        }
        inputQueryToIgnoreAfterRecentSelection = nil
    }

    private func start(_ rawQuery: String, delay: Duration, intent: SearchRequestIntent) {
        loader.reset()
        currentQuery = normalizedQuery(rawQuery)
        currentIntent = intent
        currentDelay = delay
        results.errorMessage = nil
        results.sectionFailures = [:]

        guard !currentQuery.isEmpty else {
            results = SearchResults()
            return
        }
        // Immediate, so that the list shows its spinner without a gap.
        Task.immediate { await loader.refresh() }
    }

    private func search() async throws -> PageResult<String> {
        let query = currentQuery
        let intent = currentIntent
        try await Task.sleep(for: currentDelay)
        let results = try await request(query)
        return PageResult(next: results.nextPostsCursor, hasMore: true) { [weak self] in
            self?.results = results
            if intent == .explicit, !results.isEmpty {
                self?.onSuccessfulExplicitSearch(query)
            }
            // Accounts count: a search without posts is not an empty page to skip.
            let total = results.posts.count + results.directActors.count + results.relatedActors.count
            return .init(inserted: total, total: total)
        }
    }

    private func loadPosts(after cursor: String) async throws -> PageResult<String> {
        let page = try await morePosts(currentQuery, cursor)
        return PageResult(next: page.endCursor, hasMore: page.hasNextPage) { [weak self] in
            guard let self else { return .init(inserted: 0, total: 0) }
            var known = Set(results.posts.compactMap(\.postID))
            let new = page.matches.map(\.result).filter { result in
                result.postID.map { known.insert($0).inserted } ?? false
            }
            results.posts += new
            return .init(inserted: new.count, total: results.posts.count)
        }
    }

    func failureMessage(for section: SearchResultSection) -> String? {
        results.sectionFailures[section]
    }

    private func normalizedQuery(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
