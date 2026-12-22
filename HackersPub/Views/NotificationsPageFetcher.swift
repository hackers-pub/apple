import Apollo
import Foundation

/// One response of the notification list.
struct NotificationsPage {
    let accountID: String
    let unreadCount: Int
    let page: NotificationFeedPage<NotificationEdge>
}

/// Fetches the first page, or the page after a cursor.
typealias NotificationsPageFetcher = @MainActor (
    _ cursor: String?,
    _ cachePolicy: CachePolicy.Query.SingleResponse
) async throws -> NotificationsPage

@MainActor
func fetchNotificationsPage(
    after cursor: String?,
    cachePolicy: CachePolicy.Query.SingleResponse
) async throws -> NotificationsPage {
    let response = try await apolloClient.fetch(
        query: HackersPub.NotificationsQuery(
            after: cursor.map { .some($0) } ?? nil,
            before: nil,
            first: 20,
            last: nil
        ),
        cachePolicy: cachePolicy
    )
    if let errors = response.errors, !errors.isEmpty {
        throw ServiceResponseError.graphQL(errors)
    }
    guard let viewer = response.data?.viewer else {
        throw ServiceResponseError.notAuthenticated
    }
    return NotificationsPage(
        accountID: viewer.id,
        unreadCount: viewer.unreadNotificationsCount,
        page: NotificationFeedPage(
            items: viewer.notifications.edges,
            endCursor: viewer.notifications.pageInfo.endCursor,
            hasNextPage: viewer.notifications.pageInfo.hasNextPage
        )
    )
}
