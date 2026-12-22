@testable import HackersPub

extension TimelineState {
    /// Sets up a loaded first page the way production does.
    @discardableResult
    mutating func replaceFirstPage(
        _ incoming: [Edge],
        pageInfo: TimelinePageInfo,
        identifier: (Edge) -> String,
        for request: TimelineRequestToken
    ) -> Bool {
        applyRefreshSnapshot(
            TimelineRefreshSnapshot(edges: incoming, pageInfo: pageInfo, completeness: .authoritative),
            identifier: identifier,
            for: request
        )
    }
}
