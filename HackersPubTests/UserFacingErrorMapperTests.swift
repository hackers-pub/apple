import Apollo
import ApolloAPI
import Foundation
@testable import HackersPub
import Testing

/// Answers with the status, headers and body named in the request's URL.
private final class StatusURLProtocol: URLProtocol {
    static let body = "secret upstream detail"

    override static func canInit(with _: URLRequest) -> Bool {
        true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let status = items.first(where: { $0.name == "status" })?.value.flatMap({ Int($0) }),
              let response = HTTPURLResponse(
                  url: url,
                  statusCode: status,
                  httpVersion: nil,
                  headerFields: ["Retry-After": "30", "Content-Type": "application/json"]
              )
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(Self.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@Suite("User-facing error mapper")
struct UserFacingErrorMapperTests {
    private func category(_ error: any Error) -> UserFacingError.Category {
        UserFacingErrorMapper.map(error, context: .timeline).category
    }

    @Test("Network errors", arguments: [
        (URLError.Code.notConnectedToInternet, UserFacingError.Category.offline),
        (.networkConnectionLost, .offline),
        (.timedOut, .timedOut),
        (.cannotConnectToHost, .serverBusy(retryAfter: nil)),
        (.dataLengthExceedsMaximum, .tooLarge),
        (.badServerResponse, .unknown)
    ])
    func networkErrors(code: URLError.Code, expected: UserFacingError.Category) {
        #expect(category(URLError(code)) == expected)
        let wrapped = NSError(domain: "wrapper", code: 1, userInfo: [NSUnderlyingErrorKey: URLError(code)])
        #expect(category(wrapped) == expected)
    }

    @Test("HTTP statuses", arguments: [
        (401, UserFacingError.Category.signedOut),
        (403, .notAllowed),
        (404, .notFound),
        (409, .conflict),
        (413, .tooLarge),
        (415, .unsupported),
        (429, .serverBusy(retryAfter: 30)),
        (503, .serverBusy(retryAfter: 30)),
        (418, .unknown)
    ])
    func httpStatuses(status: Int, expected: UserFacingError.Category) {
        #expect(UserFacingErrorMapper.category(forHTTPStatus: status, retryAfter: "30") == expected)
    }

    @Test("Retry-After accepts seconds and dates, and ignores nonsense", arguments: [
        ("120", 120 as TimeInterval?),
        ("Thu, 01 Jan 1970 00:01:30 GMT", 90),
        ("Thu, 01 Jan 1970 00:00:00 GMT", nil),
        ("-5", nil),
        ("soon", nil),
        ("99999999", 86400)
    ])
    func retryAfter(header: String, expected: TimeInterval?) {
        let category = UserFacingErrorMapper.category(
            forHTTPStatus: 503,
            retryAfter: header,
            now: Date(timeIntervalSince1970: 0)
        )
        #expect(category == .serverBusy(retryAfter: expected))
    }

    @Test("GraphQL errors use their code, then their status")
    func graphQLErrors() {
        func error(_ extensions: [String: some Hashable & Sendable]) -> GraphQLError {
            GraphQLError(["message": "secret", "extensions": extensions])
        }
        #expect(category(error(["code": "UNAUTHENTICATED"])) == .signedOut)
        #expect(category(error(["code": "FORBIDDEN"])) == .notAllowed)
        #expect(category(error(["http": ["status": 429]])) == .serverBusy(retryAfter: nil))
        #expect(category(GraphQLError(["message": "Not authorized to resolve Query.x"])) == .notAllowed)
        #expect(category(GraphQLError(["message": "secret"])) == .unknown)

        let several = [GraphQLError(["message": "secret"]), error(["code": "NOT_FOUND"])]
        #expect(UserFacingErrorMapper.map(graphQLErrors: several, context: .search).category == .notFound)
        #expect(UserFacingErrorMapper.map(graphQLErrors: [], context: .search).category == .unknown)
        #expect(category(ServiceResponseError.graphQL(several)) == .notFound)
    }

    @Test("No message repeats what the server said")
    func noServerText() {
        let secret = "relation \"accounts\" does not exist"
        let errors: [any Error] = [
            GraphQLError(["message": secret]),
            ServiceResponseError.invalidInput(field: secret),
            NSError(domain: secret, code: 1, userInfo: [NSLocalizedDescriptionKey: secret])
        ]
        for error in errors {
            let mapped = UserFacingErrorMapper.map(error, context: .compose)
            #expect(!mapped.localizedDescription.isEmpty)
            #expect(!mapped.localizedDescription.contains(secret))
            #expect(mapped.context == .compose)
        }
    }

    @Test("An error that is already mapped is left alone")
    func mappedErrorIsKept() {
        let error = UserFacingError(category: .conflict, context: .articleEditor)
        #expect(UserFacingErrorMapper.map(error, context: .timeline) == error)
    }

    @Test("Cancellations are recognized")
    func cancellation() {
        #expect(UserFacingErrorMapper.isCancellation(CancellationError()))
        #expect(UserFacingErrorMapper.isCancellation(URLError(.cancelled)))
        #expect(!UserFacingErrorMapper.isCancellation(URLError(.timedOut)))
    }

    @Test("Apollo's response error keeps its status and hides its body", arguments: [
        (403, UserFacingError.Category.notAllowed),
        (503, .serverBusy(retryAfter: 30))
    ])
    func apolloResponseError(status: Int, expected: UserFacingError.Category) async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StatusURLProtocol.self]
        let store = ApolloStore(cache: InMemoryNormalizedCache())
        let transport = try RequestChainNetworkTransport(
            urlSession: URLSession(configuration: configuration),
            interceptorProvider: DefaultInterceptorProvider.shared,
            store: store,
            endpointURL: #require(URL(string: "https://stub.invalid/graphql?status=\(status)"))
        )
        let client = ApolloClient(networkTransport: transport, store: store)

        let error = try await #require(throws: (any Error).self) {
            _ = try await client.fetch(query: HackersPub.ViewerQuery(), cachePolicy: .networkOnly)
        }
        let mapped = UserFacingErrorMapper.map(error, context: .timeline)
        #expect(mapped.category == expected)
        #expect(!mapped.localizedDescription.contains(StatusURLProtocol.body))
    }
}
