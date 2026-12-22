import Apollo
@_spi(Unsafe) import ApolloAPI
import Foundation
@testable import HackersPub
import Synchronization

/// Answers GraphQL operations with JSON, decoded through the generated types.
/// Give an operation several answers for several requests; the last one repeats.
final class StubNetworkTransport: NetworkTransport {
    enum Answer: Sendable {
        case data(String)
        case errors([GraphQLError])
        case failure(URLError)
    }

    struct Request: Equatable, Sendable {
        let operation: String
        var after: String?
        var behavior: FetchBehavior?
    }

    private let answers: Mutex<[String: [Answer]]>
    private let sent = Mutex<[Request]>([])

    private let isCached: Bool

    /// Keyed by operation name.
    init(_ answers: [String: [Answer]], isCached: Bool = false) {
        self.answers = Mutex(answers)
        self.isCached = isCached
    }

    var requests: [Request] {
        sent.withLock { $0 }
    }

    func makeClient() -> ApolloClient {
        ApolloClient(networkTransport: self, store: ApolloStore(cache: InMemoryNormalizedCache()))
    }

    func send<Query: GraphQLQuery>(
        query: Query,
        fetchBehavior: FetchBehavior,
        requestConfiguration _: RequestConfiguration
    ) throws -> AsyncThrowingStream<GraphQLResponse<Query>, any Error> {
        let after = query.__variables?["after"] as? GraphQLNullable<String>
        return respond(to: Request(
            operation: Query.operationName,
            after: after?.unwrapped,
            behavior: fetchBehavior
        ))
    }

    func send<Mutation: GraphQLMutation>(
        mutation _: Mutation,
        requestConfiguration _: RequestConfiguration
    ) throws -> AsyncThrowingStream<GraphQLResponse<Mutation>, any Error> {
        respond(to: Request(operation: Mutation.operationName))
    }

    private func respond<Operation: GraphQLOperation>(
        to request: Request
    ) -> AsyncThrowingStream<GraphQLResponse<Operation>, any Error> {
        sent.withLock { $0.append(request) }
        let answer = answers.withLock { answers -> Answer? in
            guard let queue = answers[request.operation], let next = queue.first else { return nil }
            if queue.count > 1 {
                answers[request.operation]?.removeFirst()
            }
            return next
        }
        return AsyncThrowingStream { [isCached] continuation in
            Task {
                do {
                    let data: Operation.Data?
                    let errors: [GraphQLError]?
                    switch answer {
                    case let .data(json):
                        data = try await Operation.Data(data: PostJSON.object(json))
                        errors = nil
                    case let .errors(answer):
                        data = nil
                        errors = answer
                    case let .failure(error):
                        throw error
                    case nil:
                        throw URLError(.unsupportedURL)
                    }
                    continuation.yield(GraphQLResponse(
                        data: data,
                        extensions: nil,
                        errors: errors,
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
}
