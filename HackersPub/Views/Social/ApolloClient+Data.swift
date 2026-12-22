import Apollo
import ApolloAPI

extension ApolloClient {
    /// Fetches a query and returns its data. Any GraphQL error counts as a failure.
    func data<Query: GraphQLQuery>(
        of query: Query,
        cachePolicy: CachePolicy.Query.SingleResponse
    ) async throws -> Query.Data where Query.ResponseFormat == SingleResponseFormat {
        try await response(of: query, cachePolicy: cachePolicy).data
    }

    /// The same, and whether the data came from the cache.
    func response<Query: GraphQLQuery>(
        of query: Query,
        cachePolicy: CachePolicy.Query.SingleResponse
    ) async throws -> (data: Query.Data, isCached: Bool) where Query.ResponseFormat == SingleResponseFormat {
        let response = try await fetch(query: query, cachePolicy: cachePolicy)
        if let errors = response.errors, !errors.isEmpty {
            throw ServiceResponseError.graphQL(errors)
        }
        guard let data = response.data else {
            throw ServiceResponseError.unexpectedResponse
        }
        return (data, response.source == .cache)
    }
}
