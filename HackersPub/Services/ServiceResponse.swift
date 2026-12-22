import Apollo
import Foundation

extension ApolloClient {
    /// Sends a mutation and returns its data. Any GraphQL error counts as a failure, because the
    /// server reports expected refusals as typed results instead.
    func payload<Mutation: GraphQLMutation>(of mutation: Mutation) async throws -> Mutation.Data
        where Mutation.ResponseFormat == SingleResponseFormat {
        let response = try await perform(mutation: mutation)
        if let errors = response.errors, !errors.isEmpty {
            throw ServiceResponseError.graphQL(errors)
        }
        guard let data = response.data else {
            throw ServiceResponseError.unexpectedResponse
        }
        return data
    }
}

extension ServiceResponseError {
    /// The refusal that a mutation's result union reported.
    init(invalidInputPath: String?, isNotAuthenticated: Bool, isNotAllowed: Bool = false) {
        self = if isNotAuthenticated {
            .notAuthenticated
        } else if isNotAllowed {
            .notAllowed
        } else if let invalidInputPath {
            .invalidInput(field: invalidInputPath)
        } else {
            .unexpectedResponse
        }
    }
}
