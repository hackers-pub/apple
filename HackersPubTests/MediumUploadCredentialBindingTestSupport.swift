import Apollo
import ApolloAPI
import Foundation
@testable import HackersPub
import Testing

/// One live session read by both the upload scope provider and the production auth interceptor,
/// the way AuthManager.shared.sessionToken feeds both in the app.
final class SharedLiveSession: MediumUploadScopeProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var token: String?
    private var pendingSwitch: (afterScopeReads: Int, token: String?)?
    private var scopeReads = 0

    init(token: String?) {
        self.token = token
    }

    /// The `count`-th scope read still observes the current session; the switch lands right after it.
    func switchSession(afterScopeReads count: Int, to token: String?) {
        lock.lock()
        pendingSwitch = (count, token)
        lock.unlock()
    }

    func currentScope() async throws -> MediumUploadCheckpointScope {
        guard let current = readScopeToken() else {
            throw MediumUploadError.notAuthenticated
        }
        return MediumUploadCheckpointScope(accountOrSessionIdentifier: current)
    }

    private func readScopeToken() -> String? {
        lock.lock()
        defer { lock.unlock() }
        scopeReads += 1
        let current = token
        if let pending = pendingSwitch, scopeReads >= pending.afterScopeReads {
            token = pending.token
            pendingSwitch = nil
        }
        return current
    }

    func liveToken() -> String? {
        lock.lock()
        defer { lock.unlock() }
        return token
    }
}

/// Records the Authorization header that actually reached the wire for each GraphQL operation.
final class CredentialRecordingGraphQLController: @unchecked Sendable {
    struct RecordedRequest: Equatable {
        let operation: String
        let authorization: String?
    }

    private let lock = NSLock()
    private let uploadHost: String
    private let clock: any MediumUploadClock
    private var recorded: [RecordedRequest] = []
    private var startCount = 0

    init(uploadHost: String, clock: any MediumUploadClock) {
        self.uploadHost = uploadHost
        self.clock = clock
    }

    func handle(body: Data, authorization: String?) -> Data {
        let bodyString = String(bytes: body, encoding: .utf8) ?? ""
        if bodyString.contains("StartMediumUploadMutation") {
            lock.lock()
            recorded.append(RecordedRequest(operation: "start", authorization: authorization))
            startCount += 1
            let uploadID = "upload-\(startCount)"
            lock.unlock()
            let expiresAt = ISO8601DateFormatter().string(from: clock.now().addingTimeInterval(60 * 60))
            return json([
                "data": [
                    "startMediumUpload": [
                        "__typename": "StartMediumUploadPayload",
                        "uploadId": uploadID,
                        "uploadUrl": "https://\(uploadHost)/\(uploadID)",
                        "method": "PUT",
                        "headers": [],
                        "expires": expiresAt
                    ]
                ]
            ])
        }

        if bodyString.contains("FinishMediumUploadMutation") {
            let object = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
            let uploadID = ((object?["variables"] as? [String: Any])?["uploadId"] as? String) ?? "unknown"
            lock.lock()
            recorded.append(RecordedRequest(operation: "finish", authorization: authorization))
            lock.unlock()
            return json([
                "data": [
                    "finishMediumUpload": [
                        "__typename": "FinishMediumUploadPayload",
                        "medium": [
                            "__typename": "Medium",
                            "id": "Medium:medium-\(uploadID)",
                            "uuid": "medium-\(uploadID)",
                            "url": "https://hackers.pub/media/\(uploadID)",
                            "type": "image/png",
                            "width": 1,
                            "height": 1,
                            "contentHash": NSNull()
                        ]
                    ]
                ]
            ])
        }

        lock.lock()
        recorded.append(RecordedRequest(operation: "other", authorization: authorization))
        lock.unlock()
        return json(["errors": [["message": "unexpected operation"]]])
    }

    func requests() -> [RecordedRequest] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    private func json(_ object: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
    }
}

class CredentialRecordingURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    private static var controllers: [String: CredentialRecordingGraphQLController] = [:]

    static func register(_ controller: CredentialRecordingGraphQLController, for host: String) {
        lock.lock()
        controllers[host] = controller
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool {
        controller(for: request.url?.host) != nil
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url, let controller = Self.controller(for: url.host) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let data = controller.handle(
            body: Self.bodyData(from: request),
            authorization: request.value(forHTTPHeaderField: "Authorization")
        )
        guard let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        ) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func controller(for host: String?) -> CredentialRecordingGraphQLController? {
        guard let host else { return nil }
        lock.lock()
        defer { lock.unlock() }
        return controllers[host]
    }

    private static func bodyData(from request: URLRequest) -> Data {
        if let body = request.httpBody {
            return body
        }
        guard let stream = request.httpBodyStream else {
            return Data()
        }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

/// Routes every GraphQL request through the production interceptor chain (`CustomInterceptorProvider`).
struct CredentialBindingFixture {
    let liveSession: SharedLiveSession
    let graphQL: CredentialRecordingGraphQLController
    let uploadController: CheckpointUploadRequestController
    let client: ApolloClient
    let uploadSession: URLSession
    let clock: MutableMediumUploadClock
    let checkpointFileURL: URL
    let uploadHost: String

    init(initialToken: String) throws {
        let identifier = UUID().uuidString
        checkpointFileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("medium-upload-credential-binding-\(identifier)", isDirectory: true)
            .appendingPathComponent("checkpoints.json")
        uploadHost = "credential-upload-\(identifier).example"
        let graphQLHost = "credential-graphql-\(identifier).example"
        clock = MutableMediumUploadClock()
        liveSession = SharedLiveSession(token: initialToken)

        uploadController = CheckpointUploadRequestController(behavior: .succeed)
        CheckpointUploadURLProtocol.register(uploadController, for: uploadHost)
        graphQL = CredentialRecordingGraphQLController(uploadHost: uploadHost, clock: clock)
        CredentialRecordingURLProtocol.register(graphQL, for: graphQLHost)

        let graphQLConfiguration = URLSessionConfiguration.ephemeral
        graphQLConfiguration.protocolClasses = [CredentialRecordingURLProtocol.self]
        let store = ApolloStore(cache: InMemoryNormalizedCache())
        let liveSession = liveSession
        let transport = try RequestChainNetworkTransport(
            urlSession: URLSession(configuration: graphQLConfiguration),
            interceptorProvider: CustomInterceptorProvider(sessionToken: { liveSession.liveToken() }),
            store: store,
            endpointURL: #require(URL(string: "https://\(graphQLHost)/graphql"))
        )
        client = ApolloClient(networkTransport: transport, store: store)

        let uploadConfiguration = URLSessionConfiguration.ephemeral
        uploadConfiguration.protocolClasses = [CheckpointUploadURLProtocol.self]
        uploadSession = URLSession(configuration: uploadConfiguration)
    }

    func makeStore() -> FileMediumUploadCheckpointStore {
        FileMediumUploadCheckpointStore(fileURL: checkpointFileURL, clock: clock)
    }

    func makeService() -> MediumUploadService {
        MediumUploadService(
            client: client,
            session: uploadSession,
            checkpointStore: makeStore(),
            scopeProvider: liveSession,
            clock: clock
        )
    }

    func checkpointKey(data: Data, scopeIdentifier: String) throws -> MediumUploadCheckpointKey {
        let payload = try ImagePayloadPolicy.payload(from: data)
        return MediumUploadCheckpointKey(
            scope: MediumUploadCheckpointScope(accountOrSessionIdentifier: scopeIdentifier),
            contentType: payload.contentType,
            data: payload.data
        )
    }
}
