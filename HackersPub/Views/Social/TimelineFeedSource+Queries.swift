import Apollo
import ApolloAPI
import Foundation

/// The part of a connection to request.
enum TimelineFeedWindow {
    case first(Int, after: String?)
    case last(Int, before: String)

    var first: GraphQLNullable<Int32> {
        if case let .first(count, _) = self { .some(Int32(count)) } else { nil }
    }

    var last: GraphQLNullable<Int32> {
        if case let .last(count, _) = self { .some(Int32(count)) } else { nil }
    }

    var after: GraphQLNullable<String> {
        if case let .first(_, cursor?) = self { .some(cursor) } else { nil }
    }

    var before: GraphQLNullable<String> {
        if case let .last(_, cursor) = self { .some(cursor) } else { nil }
    }
}

@MainActor
extension TimelineFeedSource {
    /// A feed that one query serves in both directions. The first load shows the
    /// cached page while the network runs; everything else skips the cache.
    init<Query: GraphQLQuery>(
        host: PostContentListHost,
        client: ApolloClient = apolloClient,
        pageSize: Int = 20,
        errorFallback: String,
        query: @escaping (TimelineFeedWindow) -> Query,
        connection: @escaping (Query.Data) -> TimelineFeedConnection<Edge>,
        cursor: @escaping (Edge) -> String,
        post: @escaping (Edge) -> HackersPub.PostFields,
        sharerID: @escaping (Edge) -> String? = { _ in nil }
    ) where Query.ResponseFormat == SingleResponseFormat {
        let feedResponse: (GraphQLResponse<Query>) throws -> TimelineFeedResponse<Edge> = { response in
            if response.data == nil, let errors = response.errors, !errors.isEmpty {
                throw ServiceResponseError.graphQL(errors)
            }
            return TimelineFeedResponse(
                connection: response.data.map(connection),
                errorMessages: timelineGraphQLErrorMessages(response.errors),
                isCached: response.source == .cache
            )
        }
        let fetch: @MainActor (TimelineFeedWindow) async throws -> TimelineFeedResponse<Edge> = { window in
            try await feedResponse(client.fetch(query: query(window), cachePolicy: .networkOnly))
        }
        self.init(
            fetchInitial: { receive in
                let responses = try client.fetch(
                    query: query(.first(pageSize, after: nil)),
                    cachePolicy: .cacheAndNetwork
                )
                for try await response in responses {
                    try receive(feedResponse(response))
                }
            },
            fetchRefreshPage: { count in try await fetch(.first(count, after: nil)) },
            fetchOlder: { cursor in try await fetch(.first(pageSize, after: cursor)) },
            fetchNewer: { cursor in try await fetch(.last(pageSize, before: cursor)) },
            identifier: { post($0).id },
            cursor: cursor,
            identity: { postListItemIdentity(rowID: post($0).id, post: post($0)) },
            errorFallback: errorFallback,
            host: host,
            subject: { PostRowSubject(post: post($0), sharerID: sharerID($0)) },
            seed: { PostInteractionSeed(post: post($0)) }
        )
    }
}

@MainActor
extension TimelineFeedSource where Edge == HackersPub.PublicTimelineQuery.Data.PublicTimeline.Edge {
    static func publicTimeline(client: ApolloClient = apolloClient) -> Self {
        Self(
            host: .timeline,
            client: client,
            errorFallback: timelineErrorFallback,
            query: { window in
                HackersPub.PublicTimelineQuery(
                    after: window.after, before: window.before, first: window.first, last: window.last
                )
            },
            connection: { data in
                let pageInfo = data.publicTimeline.pageInfo
                return TimelineFeedConnection(
                    edges: data.publicTimeline.edges,
                    pageInfo: TimelinePageInfo(
                        hasPreviousPage: pageInfo.hasPreviousPage,
                        hasNextPage: pageInfo.hasNextPage,
                        startCursor: pageInfo.startCursor,
                        endCursor: pageInfo.endCursor
                    )
                )
            },
            cursor: \.cursor,
            post: \.node.fragments.postFields,
            sharerID: { $0.lastSharer?.fragments.actorFields.id }
        )
    }
}

@MainActor
extension TimelineFeedSource where Edge == HackersPub.PersonalTimelineQuery.Data.PersonalTimeline.Edge {
    static func personalTimeline(client: ApolloClient = apolloClient) -> Self {
        Self(
            host: .timeline,
            client: client,
            errorFallback: timelineErrorFallback,
            query: { window in
                HackersPub.PersonalTimelineQuery(
                    after: window.after, before: window.before, first: window.first, last: window.last
                )
            },
            connection: { data in
                let pageInfo = data.personalTimeline.pageInfo
                return TimelineFeedConnection(
                    edges: data.personalTimeline.edges,
                    pageInfo: TimelinePageInfo(
                        hasPreviousPage: pageInfo.hasPreviousPage,
                        hasNextPage: pageInfo.hasNextPage,
                        startCursor: pageInfo.startCursor,
                        endCursor: pageInfo.endCursor
                    )
                )
            },
            cursor: \.cursor,
            post: \.node.fragments.postFields,
            sharerID: { $0.lastSharer?.fragments.actorFields.id }
        )
    }
}

@MainActor
extension TimelineFeedSource where Edge == HackersPub.LocalTimelineQuery.Data.PublicTimeline.Edge {
    static func localTimeline(client: ApolloClient = apolloClient) -> Self {
        Self(
            host: .timeline,
            client: client,
            errorFallback: timelineErrorFallback,
            query: { window in
                HackersPub.LocalTimelineQuery(
                    after: window.after, before: window.before, first: window.first, last: window.last
                )
            },
            connection: { data in
                let pageInfo = data.publicTimeline.pageInfo
                return TimelineFeedConnection(
                    edges: data.publicTimeline.edges,
                    pageInfo: TimelinePageInfo(
                        hasPreviousPage: pageInfo.hasPreviousPage,
                        hasNextPage: pageInfo.hasNextPage,
                        startCursor: pageInfo.startCursor,
                        endCursor: pageInfo.endCursor
                    )
                )
            },
            cursor: \.cursor,
            post: \.node.fragments.postFields,
            sharerID: { $0.lastSharer?.fragments.actorFields.id }
        )
    }
}

typealias BookmarkEdge = HackersPub.BookmarksQuery.Data.Bookmarks.Edge

@MainActor
extension TimelineFeedSource where Edge == BookmarkEdge {
    static func bookmarks(_ filter: BookmarkFilter, client: ApolloClient = apolloClient) -> Self {
        Self(
            host: .bookmarks,
            client: client,
            errorFallback: NSLocalizedString("common.error.unknown", comment: "Unknown error"),
            query: { window in
                HackersPub.BookmarksQuery(
                    after: window.after,
                    before: window.before,
                    first: window.first,
                    last: window.last,
                    postType: filter.postType
                )
            },
            connection: { data in
                let pageInfo = data.bookmarks.pageInfo
                return TimelineFeedConnection(
                    edges: data.bookmarks.edges,
                    pageInfo: TimelinePageInfo(
                        hasPreviousPage: pageInfo.hasPreviousPage,
                        hasNextPage: pageInfo.hasNextPage,
                        startCursor: pageInfo.startCursor,
                        endCursor: pageInfo.endCursor
                    )
                )
            },
            cursor: \.cursor,
            post: \.node.fragments.postFields
        )
    }
}

private let timelineErrorFallback = NSLocalizedString(
    "timeline.error.unavailable",
    comment: "Timeline unavailable error"
)
