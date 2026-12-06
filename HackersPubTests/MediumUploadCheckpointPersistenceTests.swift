// swiftlint:disable file_length
import Apollo
import Foundation
@testable import HackersPub
import Testing

@Suite(.serialized)
struct MediumUploadCheckpointPersistenceTests {
    @Test
    func transientFinishSurvivesServiceAndStoreReloadWithoutAnotherStartOrPUT() async throws {
        let fixture = MediumUploadCheckpointFixture(
            finishSteps: [.transientFailure, .transientFailure, .transientFailure, .success]
        )
        let data = try checkpointTestImageData()
        let scopeIdentifier = "session-a"

        do {
            _ = try await fixture.makeService(
                scopeProvider: FixedMediumUploadScopeProvider(scopeIdentifier)
            ).uploadImageData(data)
            Issue.record("Expected bounded transient finish retries to fail")
        } catch {
            #expect(error is URLError)
        }

        let key = try fixture.checkpointKey(data: data, scopeIdentifier: scopeIdentifier)
        let reloadedCheckpoint = try await fixture.makeStore().loadCheckpoint(for: key)
        #expect(reloadedCheckpoint?.state == .finishPending)

        let medium = try await fixture.makeService(
            scopeProvider: FixedMediumUploadScopeProvider(scopeIdentifier)
        ).uploadImageData(data)

        #expect(medium.id == "medium-upload-1")
        #expect(fixture.transport.snapshot().startRequests == 1)
        #expect(await fixture.controller.snapshotRequestCount() == 1)
        #expect(fixture.transport.snapshot().finishUploadIDs == Array(repeating: "upload-1", count: 4))
        #expect(try await fixture.makeStore().loadCheckpoint(for: key) == nil)
    }

    @Test
    func finishCancellationSurvivesStoreReloadAsFinishOnlyRetry() async throws {
        let fixture = MediumUploadCheckpointFixture(finishSteps: [.cancellation, .success])
        let data = try checkpointTestImageData()
        let scopeIdentifier = "session-a"

        do {
            _ = try await fixture.makeService(
                scopeProvider: FixedMediumUploadScopeProvider(scopeIdentifier)
            ).uploadImageData(data)
            Issue.record("Expected finish cancellation")
        } catch is CancellationError {
            // Expected: the durable checkpoint must remain resumable.
        }

        let key = try fixture.checkpointKey(data: data, scopeIdentifier: scopeIdentifier)
        #expect(try await fixture.makeStore().loadCheckpoint(for: key)?.state == .finishPending)

        _ = try await fixture.makeService(
            scopeProvider: FixedMediumUploadScopeProvider(scopeIdentifier)
        ).uploadImageData(data)

        #expect(fixture.transport.snapshot().startRequests == 1)
        #expect(await fixture.controller.snapshotRequestCount() == 1)
        #expect(fixture.transport.snapshot().finishUploadIDs == ["upload-1", "upload-1"])
    }

    @Test
    func cancellationBeforePUTResponseReloadsUploadingCheckpointAndReusesTarget() async throws {
        try await verifyPUTCancellationRecovery(behavior: .suspendBeforeResponse)
    }

    @Test
    func cancellationAfterPUTResponseHeadersReloadsUploadingCheckpointAndReusesTarget() async throws {
        try await verifyPUTCancellationRecovery(behavior: .suspendAfterResponseHeaders)
    }

    @Test
    func finishSuccessClearsDurableCheckpoint() async throws {
        let fixture = MediumUploadCheckpointFixture(finishSteps: [.success, .success])
        let data = try checkpointTestImageData()
        let scopeIdentifier = "session-a"
        let provider = FixedMediumUploadScopeProvider(scopeIdentifier)
        let key = try fixture.checkpointKey(data: data, scopeIdentifier: scopeIdentifier)

        _ = try await fixture.makeService(scopeProvider: provider).uploadImageData(data)
        #expect(try await fixture.makeStore().loadCheckpoint(for: key) == nil)

        _ = try await fixture.makeService(scopeProvider: provider).uploadImageData(data)
        #expect(fixture.transport.snapshot().startRequests == 2)
        #expect(await fixture.controller.snapshotRequestCount() == 2)
        #expect(fixture.transport.snapshot().finishUploadIDs == ["upload-1", "upload-2"])
    }

    @Test
    func terminalInvalidInputClearsDurableCheckpoint() async throws {
        let fixture = MediumUploadCheckpointFixture(finishSteps: [.invalidInput, .success])
        let data = try checkpointTestImageData()
        let scopeIdentifier = "session-a"
        let provider = FixedMediumUploadScopeProvider(scopeIdentifier)
        let key = try fixture.checkpointKey(data: data, scopeIdentifier: scopeIdentifier)

        do {
            _ = try await fixture.makeService(scopeProvider: provider).uploadImageData(data)
            Issue.record("Expected terminal invalid input")
        } catch let error as MediumUploadError {
            guard case .invalidInput("uploadId") = error else {
                Issue.record("Expected invalid uploadId, received \(error)")
                return
            }
        }
        #expect(try await fixture.makeStore().loadCheckpoint(for: key) == nil)

        _ = try await fixture.makeService(scopeProvider: provider).uploadImageData(data)
        #expect(fixture.transport.snapshot().startRequests == 2)
        #expect(await fixture.controller.snapshotRequestCount() == 2)
    }

    private func verifyPUTCancellationRecovery(
        behavior: CheckpointUploadRequestController.Behavior
    ) async throws {
        let fixture = MediumUploadCheckpointFixture(
            finishSteps: [.success],
            uploadBehavior: behavior
        )
        let data = try checkpointTestImageData()
        let scopeIdentifier = "session-a"
        let provider = FixedMediumUploadScopeProvider(scopeIdentifier)
        let service = fixture.makeService(scopeProvider: provider)
        let task = Task {
            try await service.uploadImageData(data)
        }

        await fixture.controller.waitForRequestCount(1)
        task.cancel()
        await fixture.controller.setBehavior(.succeed)
        await fixture.controller.releaseAll()

        do {
            _ = try await task.value
            Issue.record("Expected the owner upload to observe cancellation")
        } catch is CancellationError {
            // Expected.
        } catch let error as URLError {
            #expect(error.code == .cancelled)
        }

        let key = try fixture.checkpointKey(data: data, scopeIdentifier: scopeIdentifier)
        #expect(try await fixture.makeStore().loadCheckpoint(for: key)?.state == .uploading)

        _ = try await fixture.makeService(scopeProvider: provider).uploadImageData(data)

        #expect(fixture.transport.snapshot().startRequests == 1)
        #expect(await fixture.controller.snapshotRequestCount() == 2)
        #expect(fixture.transport.snapshot().finishUploadIDs == ["upload-1"])
        #expect(try await fixture.makeStore().loadCheckpoint(for: key) == nil)
    }
}

@Suite(.serialized)
struct MediumUploadFinishRetentionTests {
    @Test
    func shouldRetainPendingFinishClassifiesPermanentTransientAndCancelledErrors() {
        #expect(MediumUploadRetryPolicy.shouldRetainPendingFinish(after: CancellationError()))
        #expect(MediumUploadRetryPolicy.shouldRetainPendingFinish(after: URLError(.cancelled)))
        #expect(!MediumUploadRetryPolicy.shouldRetryFinish(error: URLError(.cancelled), attempt: 0))
        #expect(MediumUploadRetryPolicy.shouldRetainPendingFinish(after: URLError(.timedOut)))
        #expect(MediumUploadRetryPolicy.shouldRetainPendingFinish(after: URLError(.networkConnectionLost)))
        #expect(MediumUploadRetryPolicy.shouldRetainPendingFinish(after: URLError(.notConnectedToInternet)))
        #expect(MediumUploadRetryPolicy.shouldRetainPendingFinish(after: MediumUploadError.uploadTargetFailed(408)))
        #expect(MediumUploadRetryPolicy.shouldRetainPendingFinish(after: MediumUploadError.uploadTargetFailed(425)))
        #expect(MediumUploadRetryPolicy.shouldRetainPendingFinish(after: MediumUploadError.uploadTargetFailed(429)))
        #expect(MediumUploadRetryPolicy.shouldRetainPendingFinish(after: MediumUploadError.uploadTargetFailed(503)))

        #expect(!MediumUploadRetryPolicy.shouldRetainPendingFinish(after: MediumUploadError.server("boom")))
        #expect(!MediumUploadRetryPolicy.shouldRetainPendingFinish(after: MediumUploadError.missingPayload("finish")))
        #expect(!MediumUploadRetryPolicy.shouldRetainPendingFinish(after: MediumUploadError.notAuthenticated))
        #expect(!MediumUploadRetryPolicy.shouldRetainPendingFinish(after: MediumUploadError.invalidInput("uploadId")))
        #expect(!MediumUploadRetryPolicy.shouldRetainPendingFinish(after: MediumUploadError.uploadTargetFailed(400)))
        #expect(!MediumUploadRetryPolicy.shouldRetainPendingFinish(after: MediumUploadError.uploadTargetFailed(404)))
        #expect(!MediumUploadRetryPolicy.shouldRetainPendingFinish(after: URLError(.badURL)))
    }

    static let recoverableConnectivityRestrictions: [URLError.Code] = [
        .dataNotAllowed, .notConnectedToInternet, .networkConnectionLost,
        .internationalRoamingOff, .callIsActive
    ]

    @Test(arguments: recoverableConnectivityRestrictions)
    func connectivityRestrictionsRetainPendingFinish(code: URLError.Code) {
        #expect(MediumUploadRetryPolicy.shouldRetainPendingFinish(after: URLError(code)))
    }

    @Test
    func deviceRestrictionsAreRetainedButNotRetriedImmediately() {
        for code: URLError.Code in [.dataNotAllowed, .internationalRoamingOff, .callIsActive] {
            #expect(!MediumUploadRetryPolicy.shouldRetryFinish(error: URLError(code), attempt: 0))
            #expect(!MediumUploadRetryPolicy.shouldRetry(error: URLError(code), attempt: 0))
            #expect(MediumUploadRetryPolicy.shouldRetainPendingFinish(after: URLError(code)))
        }
    }

    @Test(arguments: recoverableConnectivityRestrictions)
    func connectivityRestrictedFinishRetainsFinishPendingAndNextRetryOnlyFinishes(
        code: URLError.Code
    ) async throws {
        var failedAttempts = 1
        while MediumUploadRetryPolicy.shouldRetryFinish(error: URLError(code), attempt: failedAttempts - 1) {
            failedAttempts += 1
        }
        let failures = Array(
            repeating: FinishHTTPStubController.FinishStep.urlError(code),
            count: failedAttempts
        )
        let fixture = try FinishHTTPFixture(finishSteps: failures + [.success])
        let data = try checkpointTestImageData()
        let scopeIdentifier = "session-a"
        let provider = FixedMediumUploadScopeProvider(scopeIdentifier)
        let key = try fixture.checkpointKey(data: data, scopeIdentifier: scopeIdentifier)

        do {
            _ = try await fixture.makeService(scopeProvider: provider).uploadImageData(data)
            Issue.record("Expected \(code) finish failure")
        } catch let error as URLError {
            #expect(error.code == code)
        }

        #expect(fixture.graphQLController.snapshot().finishUploadIDs.count == failedAttempts)
        #expect(try await fixture.makeStore().loadCheckpoint(for: key)?.state == .finishPending)

        let medium = try await fixture.makeService(scopeProvider: provider).uploadImageData(data)
        #expect(medium.id == "medium-upload-1")
        #expect(fixture.graphQLController.snapshot().startRequests == 1)
        #expect(await fixture.uploadController.snapshotRequestCount() == 1)
        #expect(
            fixture.graphQLController.snapshot().finishUploadIDs ==
                Array(repeating: "upload-1", count: failedAttempts + 1)
        )
        #expect(try await fixture.makeStore().loadCheckpoint(for: key) == nil)
    }

    @Test
    func permanentServerFinishErrorDeletesFinishPendingAndNextRetryStartsFresh() async throws {
        try await verifyPermanentHTTPFinishFailureClearsCheckpoint(
            step: .serverError("Finish failed on server")
        ) { error in
            guard case .server = error as? MediumUploadError else {
                Issue.record("Expected MediumUploadError.server, received \(error)")
                return
            }
        }
    }

    @Test
    func missingFinishPayloadDeletesFinishPendingAndNextRetryStartsFresh() async throws {
        try await verifyPermanentHTTPFinishFailureClearsCheckpoint(
            step: .missingPayload
        ) { error in
            guard case .missingPayload("finish") = error as? MediumUploadError else {
                Issue.record("Expected missingPayload(\"finish\"), received \(error)")
                return
            }
        }
    }

    @Test
    func unauthenticatedFinishErrorDeletesFinishPendingAndNextRetryStartsFresh() async throws {
        try await verifyPermanentHTTPFinishFailureClearsCheckpoint(
            step: .notAuthenticated
        ) { error in
            guard case .notAuthenticated = error as? MediumUploadError else {
                Issue.record("Expected notAuthenticated, received \(error)")
                return
            }
        }
    }

    @Test
    func http400And404FinishErrorsDeleteFinishPendingAndNextRetryStartsFresh() async throws {
        for statusCode in [400, 404] {
            try await verifyPermanentHTTPFinishFailureClearsCheckpoint(
                step: .httpStatus(statusCode)
            ) { error in
                guard let responseError = error as? ResponseCodeInterceptor.ResponseCodeError else {
                    Issue.record("Expected ResponseCodeError(\(statusCode)), received \(error)")
                    return
                }
                #expect(responseError.response.statusCode == statusCode)
            }
        }
    }

    @Test
    func http503FinishErrorRetainsFinishPendingAcrossStoreReload() async throws {
        let fixture = try FinishHTTPFixture(
            finishSteps: [.httpStatus(503), .httpStatus(503), .httpStatus(503), .success]
        )
        let data = try checkpointTestImageData()
        let scopeIdentifier = "session-a"
        let provider = FixedMediumUploadScopeProvider(scopeIdentifier)
        let key = try fixture.checkpointKey(data: data, scopeIdentifier: scopeIdentifier)

        do {
            _ = try await fixture.makeService(scopeProvider: provider).uploadImageData(data)
            Issue.record("Expected transient HTTP 503 finish retries to fail")
        } catch let error as ResponseCodeInterceptor.ResponseCodeError {
            #expect(error.response.statusCode == 503)
        }

        #expect(try await fixture.makeStore().loadCheckpoint(for: key)?.state == .finishPending)

        let medium = try await fixture.makeService(scopeProvider: provider).uploadImageData(data)
        #expect(medium.id == "medium-upload-1")
        #expect(fixture.graphQLController.snapshot().startRequests == 1)
        #expect(await fixture.uploadController.snapshotRequestCount() == 1)
        #expect(
            fixture.graphQLController.snapshot().finishUploadIDs ==
                ["upload-1", "upload-1", "upload-1", "upload-1"]
        )
        #expect(try await fixture.makeStore().loadCheckpoint(for: key) == nil)
    }

    @Test
    func urlCancelledFinishSurvivesStoreReloadAsFinishOnlyRetry() async throws {
        let fixture = try FinishHTTPFixture(finishSteps: [.urlCancelled, .success])
        let data = try checkpointTestImageData()
        let scopeIdentifier = "session-a"
        let provider = FixedMediumUploadScopeProvider(scopeIdentifier)
        let key = try fixture.checkpointKey(data: data, scopeIdentifier: scopeIdentifier)

        do {
            _ = try await fixture.makeService(scopeProvider: provider).uploadImageData(data)
            Issue.record("Expected URLError.cancelled finish failure")
        } catch let error as URLError {
            #expect(error.code == .cancelled)
        }

        #expect(try await fixture.makeStore().loadCheckpoint(for: key)?.state == .finishPending)

        let medium = try await fixture.makeService(scopeProvider: provider).uploadImageData(data)
        #expect(medium.id == "medium-upload-1")
        #expect(fixture.graphQLController.snapshot().startRequests == 1)
        #expect(await fixture.uploadController.snapshotRequestCount() == 1)
        #expect(fixture.graphQLController.snapshot().finishUploadIDs == ["upload-1", "upload-1"])
        #expect(try await fixture.makeStore().loadCheckpoint(for: key) == nil)
    }

    private func verifyPermanentHTTPFinishFailureClearsCheckpoint(
        step: FinishHTTPStubController.FinishStep,
        verifyError: (any Error) -> Void
    ) async throws {
        let fixture = try FinishHTTPFixture(finishSteps: [step, .success])
        let data = try checkpointTestImageData()
        let scopeIdentifier = "session-a"
        let provider = FixedMediumUploadScopeProvider(scopeIdentifier)
        let key = try fixture.checkpointKey(data: data, scopeIdentifier: scopeIdentifier)

        do {
            _ = try await fixture.makeService(scopeProvider: provider).uploadImageData(data)
            Issue.record("Expected permanent finish failure to be thrown")
        } catch {
            verifyError(error)
        }

        #expect(try await fixture.makeStore().loadCheckpoint(for: key) == nil)
        #expect(fixture.graphQLController.snapshot().startRequests == 1)
        #expect(await fixture.uploadController.snapshotRequestCount() == 1)
        #expect(fixture.graphQLController.snapshot().finishUploadIDs == ["upload-1"])

        let medium = try await fixture.makeService(scopeProvider: provider).uploadImageData(data)
        #expect(medium.id == "medium-upload-2")
        #expect(fixture.graphQLController.snapshot().startRequests == 2)
        #expect(await fixture.uploadController.snapshotRequestCount() == 2)
        #expect(fixture.graphQLController.snapshot().finishUploadIDs == ["upload-1", "upload-2"])
        #expect(try await fixture.makeStore().loadCheckpoint(for: key) == nil)
    }
}

private struct FinishHTTPInterceptorProvider: InterceptorProvider {
    func graphQLInterceptors<Operation: GraphQLOperation>(
        for operation: Operation
    ) -> [any GraphQLInterceptor] {
        DefaultInterceptorProvider.shared.graphQLInterceptors(for: operation)
    }
}

private final class FinishHTTPStubController: @unchecked Sendable {
    enum FinishStep {
        case success
        case serverError(String)
        case missingPayload
        case notAuthenticated
        case httpStatus(Int)
        case urlCancelled
        case urlError(URLError.Code)
    }

    enum Outcome {
        case response(statusCode: Int, data: Data)
        case error(any Error)
    }

    private let lock = NSLock()
    private let uploadHost: String
    private let clock: any MediumUploadClock
    private var finishSteps: [FinishStep]
    private var startRequestCount = 0
    private var finishUploadIDs: [String] = []

    init(
        uploadHost: String,
        finishSteps: [FinishStep],
        clock: any MediumUploadClock
    ) {
        self.uploadHost = uploadHost
        self.finishSteps = finishSteps
        self.clock = clock
    }

    func handle(requestBody: Data) -> Outcome {
        let bodyString = String(bytes: requestBody, encoding: .utf8) ?? ""
        if bodyString.contains("StartMediumUploadMutation") {
            lock.lock()
            startRequestCount += 1
            let uploadID = "upload-\(startRequestCount)"
            lock.unlock()
            let expiresAt = ISO8601DateFormatter().string(
                from: clock.now().addingTimeInterval(60 * 60)
            )
            return jsonOutcome(
                statusCode: 200,
                object: [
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
                ]
            )
        }

        if bodyString.contains("FinishMediumUploadMutation") {
            let json = (try? JSONSerialization.jsonObject(with: requestBody)) as? [String: Any]
            let variables = json?["variables"] as? [String: Any]
            let uploadID = (variables?["uploadId"] as? String) ?? "unknown"

            lock.lock()
            finishUploadIDs.append(uploadID)
            let step = finishSteps.isEmpty ? .success : finishSteps.removeFirst()
            lock.unlock()

            return finishOutcome(step: step, uploadID: uploadID)
        }

        return .error(URLError(.unsupportedURL))
    }

    func snapshot() -> (startRequests: Int, finishUploadIDs: [String]) {
        lock.lock()
        defer { lock.unlock() }
        return (startRequestCount, finishUploadIDs)
    }

    private func finishOutcome(step: FinishStep, uploadID: String) -> Outcome {
        switch step {
        case .success:
            return jsonOutcome(statusCode: 200, object: finishSuccessObject(uploadID: uploadID))
        case let .serverError(message):
            return jsonOutcome(
                statusCode: 200,
                object: ["data": NSNull(), "errors": [["message": message]]]
            )
        case .missingPayload:
            return jsonOutcome(
                statusCode: 200,
                object: ["data": ["finishMediumUpload": ["__typename": "UnknownFinishResult"]]]
            )
        case .notAuthenticated:
            return jsonOutcome(
                statusCode: 200,
                object: [
                    "data": [
                        "finishMediumUpload": [
                            "__typename": "NotAuthenticatedError",
                            "notAuthenticated": "not authenticated"
                        ]
                    ]
                ]
            )
        case let .httpStatus(statusCode):
            return jsonOutcome(
                statusCode: statusCode,
                object: ["errors": [["message": "HTTP \(statusCode)"]]]
            )
        case .urlCancelled:
            return .error(URLError(.cancelled))
        case let .urlError(code):
            return .error(URLError(code))
        }
    }

    private func finishSuccessObject(uploadID: String) -> [String: Any] {
        [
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
        ]
    }

    private func jsonOutcome(statusCode: Int, object: [String: Any]) -> Outcome {
        do {
            let data = try JSONSerialization.data(withJSONObject: object)
            return .response(statusCode: statusCode, data: data)
        } catch {
            return .error(error)
        }
    }
}

private class FinishHTTPStubURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    private static var controllers: [String: FinishHTTPStubController] = [:]

    static func register(_ controller: FinishHTTPStubController, for host: String) {
        lock.lock()
        controllers[host] = controller
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool {
        guard let host = request.url?.host else { return false }
        lock.lock()
        defer { lock.unlock() }
        return controllers[host] != nil
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url,
              let host = url.host,
              let controller = Self.controller(for: host)
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        switch controller.handle(requestBody: Self.requestBodyData(from: request)) {
        case let .response(statusCode, data):
            guard let response = HTTPURLResponse(
                url: url,
                statusCode: statusCode,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            ) else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        case let .error(error):
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    private static func controller(for host: String) -> FinishHTTPStubController? {
        lock.lock()
        defer { lock.unlock() }
        return controllers[host]
    }

    private static func requestBodyData(from request: URLRequest) -> Data {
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
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

private struct FinishHTTPFixture {
    let checkpointFileURL: URL
    let uploadController: CheckpointUploadRequestController
    let graphQLController: FinishHTTPStubController
    let client: ApolloClient
    let uploadSession: URLSession
    let clock: MutableMediumUploadClock

    init(finishSteps: [FinishHTTPStubController.FinishStep]) throws {
        let identifier = UUID().uuidString
        checkpointFileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("medium-upload-http-finish-\(identifier)", isDirectory: true)
            .appendingPathComponent("checkpoints.json")
        let uploadHost = "finish-upload-\(identifier).example"
        let graphQLHost = "finish-graphql-\(identifier).example"
        clock = MutableMediumUploadClock()
        uploadController = CheckpointUploadRequestController(behavior: .succeed)
        CheckpointUploadURLProtocol.register(uploadController, for: uploadHost)

        graphQLController = FinishHTTPStubController(
            uploadHost: uploadHost,
            finishSteps: finishSteps,
            clock: clock
        )
        FinishHTTPStubURLProtocol.register(graphQLController, for: graphQLHost)

        let graphQLConfig = URLSessionConfiguration.ephemeral
        graphQLConfig.protocolClasses = [FinishHTTPStubURLProtocol.self]
        let graphQLSession = URLSession(configuration: graphQLConfig)
        let store = ApolloStore(cache: InMemoryNormalizedCache())
        let endpointURL = try #require(URL(string: "https://\(graphQLHost)/graphql"))
        let transport = RequestChainNetworkTransport(
            urlSession: graphQLSession,
            interceptorProvider: FinishHTTPInterceptorProvider(),
            store: store,
            endpointURL: endpointURL
        )
        client = ApolloClient(networkTransport: transport, store: store)

        let uploadConfig = URLSessionConfiguration.ephemeral
        uploadConfig.protocolClasses = [CheckpointUploadURLProtocol.self]
        uploadSession = URLSession(configuration: uploadConfig)
    }

    func makeStore() -> FileMediumUploadCheckpointStore {
        FileMediumUploadCheckpointStore(fileURL: checkpointFileURL, clock: clock)
    }

    func makeService(scopeProvider: any MediumUploadScopeProviding) -> MediumUploadService {
        MediumUploadService(
            client: client,
            session: uploadSession,
            checkpointStore: makeStore(),
            scopeProvider: scopeProvider,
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
