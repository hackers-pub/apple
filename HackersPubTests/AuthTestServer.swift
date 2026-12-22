import Apollo
import Foundation
@testable import HackersPub
import Synchronization

/// Answers an AuthManager's requests through the app's real interceptors and URLSession, without a network.
final class AuthTestServer: Sendable {
    enum Reply: Sendable {
        case json(String, status: Int = 200)
        case failure(URLError.Code)
        /// Never answers, until failStalledRequests is called.
        case stall
    }

    struct Request: Equatable, Sendable {
        let operation: String
        let authorization: String?
        let timeout: TimeInterval
    }

    private struct State {
        var replies: [String: [Reply]] = [:]
        var requests: [Request] = []
        var waiters: [(operation: String, count: Int, continuation: CheckedContinuation<Void, Never>)] = []
        var stalled: [@Sendable () -> Void] = []
    }

    private static let servers = Mutex<[String: AuthTestServer]>([:])
    private let state = Mutex(State())
    private let host = "\(UUID().uuidString.lowercased()).invalid"

    init() {
        Self.servers.withLock { $0[host] = self }
    }

    static func server(for url: URL?) -> AuthTestServer? {
        servers.withLock { servers in url?.host.flatMap { servers[$0] } }
    }

    /// Replies are used in order. An operation without one fails as if offline.
    func reply(to operation: String, _ replies: Reply...) {
        state.withLock { $0.replies[operation, default: []] += replies }
    }

    func requests(_ operation: String) -> [Request] {
        state.withLock { $0.requests.filter { $0.operation == operation } }
    }

    func waitForRequest(_ operation: String, count: Int = 1) async {
        await withCheckedContinuation { continuation in
            let isReady = state.withLock { state in
                if state.requests.count(where: { $0.operation == operation }) >= count { return true }
                state.waiters.append((operation, count, continuation))
                return false
            }
            if isReady { continuation.resume() }
        }
    }

    func failStalledRequests() {
        let stalled = state.withLock { state in
            defer { state.stalled = [] }
            return state.stalled
        }
        stalled.forEach { $0() }
    }

    func makeClient(
        sessionRejected: @escaping AuthInterceptor.SessionRejectionHandler = { _ in },
        sessionToken: @escaping AuthInterceptor.SessionTokenSource
    ) -> ApolloClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AuthTestURLProtocol.self]
        let store = ApolloStore(cache: InMemoryNormalizedCache())
        return ApolloClient(
            networkTransport: RequestChainNetworkTransport(
                urlSession: URLSession(configuration: configuration),
                interceptorProvider: CustomInterceptorProvider(
                    sessionToken: sessionToken,
                    sessionRejected: sessionRejected
                ),
                store: store,
                endpointURL: URL(string: "https://\(host)/graphql")!
            ),
            store: store
        )
    }

    fileprivate func receive(_ request: Request, whenStalledFails fail: @escaping @Sendable () -> Void) -> Reply {
        let (reply, ready) = state.withLock { state in
            state.requests.append(request)
            var queue = state.replies[request.operation] ?? []
            let reply = queue.isEmpty ? .failure(.notConnectedToInternet) : queue.removeFirst()
            state.replies[request.operation] = queue
            if case .stall = reply { state.stalled.append(fail) }
            let requests = state.requests
            let isReady = { (operation: String, count: Int) in
                requests.count(where: { $0.operation == operation }) >= count
            }
            let ready = state.waiters.filter { isReady($0.operation, $0.count) }.map(\.continuation)
            state.waiters.removeAll { isReady($0.operation, $0.count) }
            return (reply, ready)
        }
        ready.forEach { $0.resume() }
        return reply
    }

    static func viewer(id: String = "account-1", username: String = "alice") -> Reply {
        .json("""
        {"data": {"viewer": {
            "__typename": "Account", "id": "\(id)", "uuid": "8a68d305-54a1-4d17-b7cd-73428d8fa947",
            "username": "\(username)", "name": "Alice", "bio": "", "avatarMediumId": null,
            "defaultNoteVisibility": "PUBLIC", "defaultQuotePolicy": "EVERYONE",
            "actor": {"__typename": "Actor", "id": "actor-1", "name": "Alice", "rawName": "Alice",
                "handle": "@\(username)@hackers.pub", "avatarUrl": "https://hackers.pub/avatar.png"},
            "handle": "@\(username)@hackers.pub", "links": []
        }}}
        """)
    }
}

private final class AuthTestURLProtocol: URLProtocol, @unchecked Sendable {
    override static func canInit(with request: URLRequest) -> Bool {
        AuthTestServer.server(for: request.url) != nil
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let server = AuthTestServer.server(for: request.url), let url = request.url else { return }
        let received = AuthTestServer.Request(
            operation: Self.operationName(of: request),
            authorization: request.value(forHTTPHeaderField: "Authorization"),
            timeout: request.timeoutInterval
        )
        switch server.receive(received, whenStalledFails: { self.fail(.timedOut) }) {
        case .stall:
            return
        case let .failure(code):
            fail(code)
        case let .json(body, status):
            let response = HTTPURLResponse(
                url: url,
                statusCode: status,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}

    private func fail(_ code: URLError.Code) {
        client?.urlProtocol(self, didFailWithError: URLError(code))
    }

    private static func operationName(of request: URLRequest) -> String {
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var buffer = [UInt8](repeating: 0, count: 4096)
            while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
                body.append(contentsOf: buffer[..<count])
            }
        }
        let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        return json?["operationName"] as? String ?? ""
    }
}

/// Everything that survives a relaunch, with managers that share it.
@MainActor
final class AuthTestDevice {
    let server = AuthTestServer()
    let credentials: TestSessionCredentialStore
    let invalidations = TestSessionInvalidationStore()
    let defaults: UserDefaults
    let identities: AccountIdentityStore
    private(set) var purgedAccounts: [CachedAccountIdentity?] = []
    /// The client of the manager launched last.
    private(set) var client: ApolloClient?
    private let drafts = RecoveryDraftStore(
        rootURL: .temporaryDirectory.appending(path: "AuthTestDevice-\(UUID().uuidString)")
    )

    init(token: String?) async {
        credentials = TestSessionCredentialStore(values: token.map { ["sessionToken": $0] } ?? [:])
        await credentials.allowDeletes()
        defaults = UserDefaults(suiteName: "AuthTestDevice-\(UUID().uuidString)")!
        identities = AccountIdentityStore(defaults: defaults)
    }

    func launch(
        pushLifecycle: (any PushSessionLifecycleHandling)? = nil,
        pendingCredentialReset: InstallationRecord? = nil
    ) -> AuthManager {
        let box = ManagerBox()
        let client = server.makeClient(
            sessionRejected: { await box.manager?.sessionWasRejected(token: $0) },
            sessionToken: { await box.manager?.sessionToken }
        )
        self.client = client
        let manager = AuthManager(
            client: client,
            sessionCredentialStore: credentials,
            sessionInvalidationStore: invalidations,
            pushLifecycle: pushLifecycle,
            purgeSteps: [
                SessionPurgeStep(name: "record") { self.purgedAccounts.append($0) },
                .recoveryDrafts(drafts)
            ],
            identityStore: identities,
            challengeStore: SignInChallengeStore(defaults: defaults),
            pendingCredentialReset: pendingCredentialReset
        )
        box.manager = manager
        return manager
    }

    /// Unsaved writing of two accounts.
    func leaveDrafts() async {
        for accountID in ["account-1", "account-2"] {
            await drafts.save(
                RecoveryDraft(content: "Unsaved"),
                for: Self.draftKey(accountID),
                claim: RecoveryDraftClaim()
            )
        }
    }

    func hasDraft(of accountID: String) async -> Bool {
        await drafts.open(String.self, for: Self.draftKey(accountID)).draft != nil
    }

    private static func draftKey(_ accountID: String) -> RecoveryDraftKey {
        RecoveryDraftKey(accountID: accountID, context: .newArticle)
    }

    @MainActor
    private final class ManagerBox {
        weak var manager: AuthManager?
    }
}

extension CachedAccountIdentity {
    static let alice = CachedAccountIdentity(
        id: "account-1",
        uuid: "8a68d305-54a1-4d17-b7cd-73428d8fa947",
        username: "alice",
        handle: "@alice@hackers.pub",
        avatarURL: URL(string: "https://hackers.pub/avatar.png")
    )
}
