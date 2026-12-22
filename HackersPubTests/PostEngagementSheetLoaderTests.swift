@_spi(Internal) import Apollo
@_spi(Internal) import ApolloAPI
import Foundation
@testable import HackersPub
import Synchronization
import Testing

/// Answers every query with the same data and records how it was asked for.
private final class EngagementTransport: NetworkTransport {
    let behaviors = Mutex<[FetchBehavior]>([])
    private let json: String
    private let isCached: Bool

    init(json: String, isCached: Bool = false) {
        self.json = json
        self.isCached = isCached
    }

    func send<Query: GraphQLQuery>(
        query _: Query,
        fetchBehavior: FetchBehavior,
        requestConfiguration _: RequestConfiguration
    ) throws -> AsyncThrowingStream<GraphQLResponse<Query>, any Error> {
        behaviors.withLock { $0.append(fetchBehavior) }
        let (json, isCached) = (json, isCached)
        return AsyncThrowingStream { continuation in
            Task {
                do {
                    let data = try await Query.Data(data: PostJSON.object(json))
                    continuation.yield(GraphQLResponse(
                        data: data,
                        extensions: nil,
                        errors: nil,
                        source: isCached ? .cache : .server,
                        dependentKeys: nil
                    ))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    func send<Mutation: GraphQLMutation>(
        mutation _: Mutation,
        requestConfiguration _: RequestConfiguration
    ) throws -> AsyncThrowingStream<GraphQLResponse<Mutation>, any Error> {
        throw URLError(.unsupportedURL)
    }
}

@MainActor
@Suite("Engagement list requests")
struct PostEngagementSheetLoaderTests {
    private static let pageInfo = """
    {"__typename": "PageInfo", "hasPreviousPage": false, "hasNextPage": false, "startCursor": null, "endCursor": null}
    """
    private static let shares = """
    {"__typename": "Query", "node": {"__typename": "Note", "shares": {
      "__typename": "PostSharesConnection", "pageInfo": \(pageInfo), "edges": [
        {"__typename": "PostSharesConnectionEdge", "cursor": "c", "node": {
          "__typename": "Note", "id": "boost", "actor": {
            "__typename": "Actor", "id": "bob", "name": null, "rawName": null,
            "handle": "@bob@example.com", "avatarUrl": "https://example.com/bob.webp"}}}]}}}
    """
    private static let quotes = """
    {"__typename": "Query", "node": {"__typename": "Note", "quotes": {
      "__typename": "PostQuotesConnection", "pageInfo": \(pageInfo), "edges": [
        {"__typename": "PostQuotesConnectionEdge", "cursor": "c", "node": \(PostJSON.post(id: "quote"))}]}}}
    """

    private func client(_ transport: EngagementTransport) -> ApolloClient {
        ApolloClient(networkTransport: transport, store: ApolloStore(cache: InMemoryNormalizedCache()))
    }

    @Test("Both lists ask the server before the cache")
    func networkFirst() async throws {
        let shares = EngagementTransport(json: Self.shares)
        let sharesPage = try await PostEngagementSheetLoader
            .shares(postID: "post", after: nil, client: client(shares)).get()
        #expect(sharesPage.items.map(\.id) == ["bob"])
        #expect(shares.behaviors.withLock(\.self) == [.NetworkFirst])

        let quotes = EngagementTransport(json: Self.quotes)
        let quotesPage = try await PostEngagementSheetLoader
            .quotes(postID: "post", after: nil, client: client(quotes), store: PostInteractionStore()).get()
        #expect(quotesPage.items.map(\.id) == ["quote"])
        #expect(quotes.behaviors.withLock(\.self) == [.NetworkFirst])
    }

    @Test("Only a server answer updates the shared state", arguments: [false, true])
    func seeding(isCached: Bool) async throws {
        let store = PostInteractionStore()
        let transport = EngagementTransport(json: Self.quotes, isCached: isCached)
        _ = try await PostEngagementSheetLoader
            .quotes(postID: "post", after: nil, client: client(transport), store: store).get()
        #expect((store.entry(forID: "quote") == nil) == isCached)
    }
}
