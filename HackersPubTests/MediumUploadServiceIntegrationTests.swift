import Apollo
import ApolloAPI
import Foundation
import Synchronization
@testable import HackersPub
import Testing

private class CountingUploadURLProtocol: URLProtocol {
    private static let requestCounts = Mutex<[String: Int]>([:])
    private static let bodies = Mutex<[String: Data]>([:])

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host?.hasPrefix("upload-") == true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url,
              let host = url.host,
              let response = HTTPURLResponse(
                  url: url,
                  statusCode: 200,
                  httpVersion: nil,
                  headerFields: nil
              )
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        Self.requestCounts.withLock { $0[host, default: 0] += 1 }
        let body = Self.body(of: request)
        Self.bodies.withLock { $0[host] = body }

        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    static func reset(host: String) {
        requestCounts.withLock { $0[host] = 0 }
    }

    static func requestCount(for host: String) -> Int {
        requestCounts.withLock { $0[host, default: 0] }
    }

    static func lastBody(for host: String) -> Data? {
        bodies.withLock { $0[host] }
    }

    private static func body(of request: URLRequest) -> Data {
        guard let stream = request.httpBodyStream else { return request.httpBody ?? Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            data.append(buffer, count: count)
        }
        return data
    }
}

private final class MediumUploadNetworkTransport: NetworkTransport, @unchecked Sendable {
    enum FinishStep {
        case transientFailure
        case success
        case invalidInput
    }

    private let lock = NSLock()
    private let uploadURL: String
    private let clock: any MediumUploadClock
    private let startUploadTTL: TimeInterval
    private var finishSteps: [FinishStep]
    private var startRequestCount = 0
    private var finishUploadIDs: [String] = []
    private var generatedAltTextRequestCount = 0

    init(
        uploadURL: String,
        finishSteps: [FinishStep],
        clock: any MediumUploadClock,
        startUploadTTL: TimeInterval
    ) {
        self.uploadURL = uploadURL
        self.finishSteps = finishSteps
        self.clock = clock
        self.startUploadTTL = startUploadTTL
    }

    func send<Query: GraphQLQuery>(
        query: Query,
        fetchBehavior _: FetchBehavior,
        requestConfiguration _: RequestConfiguration
    ) throws -> AsyncThrowingStream<GraphQLResponse<Query>, any Error> {
        if query is HackersPub.GeneratedAltTextQuery {
            lock.lock()
            generatedAltTextRequestCount += 1
            lock.unlock()
            return responseStream(data: self.generatedAltTextResponse())
        }
        return failingStream(URLError(.unsupportedURL))
    }

    func send<Mutation: GraphQLMutation>(
        mutation: Mutation,
        requestConfiguration _: RequestConfiguration
    ) throws -> AsyncThrowingStream<GraphQLResponse<Mutation>, any Error> {
        if mutation is HackersPub.StartMediumUploadMutation {
            lock.lock()
            startRequestCount += 1
            lock.unlock()
            return responseStream(data: self.startUploadResponse())
        }

        if let mutation = mutation as? HackersPub.FinishMediumUploadMutation {
            let step: FinishStep
            lock.lock()
            finishUploadIDs.append(mutation.uploadId)
            step = finishSteps.isEmpty ? .success : finishSteps.removeFirst()
            lock.unlock()

            switch step {
            case .transientFailure:
                return failingStream(URLError(.timedOut))
            case .success:
                return responseStream(data: self.finishUploadResponse())
            case .invalidInput:
                return responseStream(data: self.invalidFinishResponse())
            }
        }

        return failingStream(URLError(.unsupportedURL))
    }

    func snapshot() -> (startRequests: Int, finishUploadIDs: [String], generatedAltTextRequests: Int) {
        lock.lock()
        defer { lock.unlock() }
        return (startRequestCount, finishUploadIDs, generatedAltTextRequestCount)
    }

    private func responseStream<Operation: GraphQLOperation>(
        data: @autoclosure @escaping @Sendable () -> [String: Any]
    ) -> AsyncThrowingStream<GraphQLResponse<Operation>, any Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    let responseData = try await Operation.Data(data: data())
                    continuation.yield(
                        GraphQLResponse(
                            data: responseData,
                            extensions: nil,
                            errors: nil,
                            source: .server,
                            dependentKeys: nil
                        )
                    )
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    private func failingStream<Operation: GraphQLOperation>(
        _ error: any Error
    ) -> AsyncThrowingStream<GraphQLResponse<Operation>, any Error> {
        AsyncThrowingStream { continuation in
            continuation.finish(throwing: error)
        }
    }

    private func startUploadResponse() -> [String: Any] {
        let expiresAt = clock.now().addingTimeInterval(startUploadTTL)
        return [
            "startMediumUpload": [
                "__typename": "StartMediumUploadPayload",
                "uploadId": "upload-1",
                "uploadUrl": uploadURL,
                "method": "PUT",
                "headers": [],
                "expires": ISO8601DateFormatter().string(from: expiresAt)
            ]
        ]
    }

    private func finishUploadResponse() -> [String: Any] {
        [
            "finishMediumUpload": [
                "__typename": "FinishMediumUploadPayload",
                "medium": [
                    "__typename": "Medium",
                    "id": "Medium:medium-1",
                    "uuid": "medium-1",
                    "url": "https://hackers.pub/media/medium-1",
                    "type": "image/png",
                    "width": 1,
                    "height": 1
                ]
            ]
        ]
    }

    private func invalidFinishResponse() -> [String: Any] {
        [
            "finishMediumUpload": [
                "__typename": "InvalidInputError",
                "inputPath": "uploadId"
            ]
        ]
    }

    private func generatedAltTextResponse() -> [String: Any] {
        [
            "node": [
                "__typename": "Medium",
                "generatedAltText": "  A waterfall surrounded by green cliffs.  "
            ]
        ]
    }
}

private struct MediumUploadFixture {
    let service: MediumUploadService
    let transport: MediumUploadNetworkTransport
    let host: String
}

struct MediumUploadServiceIntegrationTests {
    @Test(arguments: [
        ImagePayloadPolicyFixtures.jpeg,
        ImagePayloadPolicyFixtures.heic,
        ImagePayloadPolicyFixtures.png,
        ImagePayloadPolicyFixtures.animatedGIF,
        ImagePayloadPolicyFixtures.animatedPNG,
        ImagePayloadPolicyFixtures.animatedWebP
    ])
    func theUploadedBytesCarryNoPrivateMetadata(original: Data) async throws {
        let sentinel = Data("SENTINEL".utf8)
        try #require(original.range(of: sentinel) != nil)
        let fixture = makeFixture(finishSteps: [.success])

        _ = try await fixture.service.uploadImageData(original)

        let body = try #require(CountingUploadURLProtocol.lastBody(for: fixture.host))
        #expect(!body.isEmpty)
        #expect(body.range(of: sentinel) == nil)
        #expect(body.range(of: Data("GPS".utf8)) == nil)
        #expect(try body == ImagePayloadPolicy.uploadPayload(from: original).data)
    }

    @Test
    func generatesAndTrimsAltTextForAnUploadedMedium() async throws {
        let fixture = makeFixture(finishSteps: [.success])
        let medium = try await fixture.service.uploadImageData(imageData())
        let nodeID = try #require(medium.nodeID)

        let altText = try await fixture.service.generateAltText(
            mediumNodeID: nodeID,
            language: "en",
            context: "Waterfalls"
        )

        #expect(altText == "A waterfall surrounded by green cliffs.")
        #expect(fixture.transport.snapshot().generatedAltTextRequests == 1)
    }

    @Test
    func retriesTransientFinishAfterTheUploadBodyWasPutOnce() async throws {
        let fixture = makeFixture(finishSteps: [.transientFailure, .success])

        let medium = try await fixture.service.uploadImageData(imageData())

        #expect(medium.id == "medium-1")
        #expect(fixture.transport.snapshot().startRequests == 1)
        #expect(fixture.transport.snapshot().finishUploadIDs == ["upload-1", "upload-1"])
        #expect(CountingUploadURLProtocol.requestCount(for: fixture.host) == 1)
    }

    @Test
    func permanentFinishPayloadErrorsAreNotRetried() async throws {
        let fixture = makeFixture(finishSteps: [.invalidInput, .success])

        do {
            _ = try await fixture.service.uploadImageData(imageData())
            Issue.record("Expected a permanent finish payload error")
        } catch let error as MediumUploadError {
            guard case .invalidInput("uploadId") = error else {
                Issue.record("Expected invalid input, received \(error)")
                return
            }
        }

        #expect(fixture.transport.snapshot().startRequests == 1)
        #expect(fixture.transport.snapshot().finishUploadIDs == ["upload-1"])
        #expect(CountingUploadURLProtocol.requestCount(for: fixture.host) == 1)
    }

    private func makeFixture(
        finishSteps: [MediumUploadNetworkTransport.FinishStep]
    ) -> MediumUploadFixture {
        let host = "upload-\(UUID().uuidString).example"
        let clock = MutableMediumUploadClock()
        CountingUploadURLProtocol.reset(host: host)
        let transport = MediumUploadNetworkTransport(
            uploadURL: "https://\(host)/medium-upload",
            finishSteps: finishSteps,
            clock: clock,
            startUploadTTL: 60 * 60
        )
        let client = ApolloClient(
            networkTransport: transport,
            store: ApolloStore(cache: InMemoryNormalizedCache())
        )
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CountingUploadURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let checkpointFileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("medium-upload-integration-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("checkpoints.json")
        return MediumUploadFixture(
            service: MediumUploadService(
                client: client,
                session: session,
                checkpointStore: FileMediumUploadCheckpointStore(
                    fileURL: checkpointFileURL,
                    clock: clock
                ),
                scopeProvider: FixedMediumUploadScopeProvider("integration-session"),
                clock: clock
            ),
            transport: transport,
            host: host
        )
    }

    private func imageData() throws -> Data {
        let encodedPNG = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8A" +
            "AusB9Y9JZYkAAAAASUVORK5CYII="
        return try #require(Data(base64Encoded: encodedPNG))
    }
}
