import Foundation
@testable import HackersPub
import Testing
import UniformTypeIdentifiers

struct MediumUploadPolicyTests {
    @Test func preservesOriginalPNGBytesAndMIMEType() throws {
        let encodedPNG = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8A" +
            "AusB9Y9JZYkAAAAASUVORK5CYII="
        let data = try #require(
            Data(base64Encoded: encodedPNG)
        )

        let payload = try ImagePayloadPolicy.payload(from: data)

        #expect(payload.data == data)
        #expect(payload.contentType == "image/png")
        #expect(payload.uniformTypeIdentifier == UTType.png.identifier)
    }

    @Test func rejectsInvalidImagePayloads() {
        #expect(throws: ImagePayloadError.invalidImage) {
            try ImagePayloadPolicy.payload(from: Data())
        }
    }

    @Test func boundsRetriesToTransientPutFailuresAndInt32Lengths() {
        #expect(MediumUploadRetryPolicy.contentLength(for: Int(Int32.max)) == Int32.max)
        #expect(MediumUploadRetryPolicy.contentLength(for: Int(Int32.max) + 1) == nil)
        #expect(MediumUploadRetryPolicy.shouldRetry(error: MediumUploadError.uploadTargetFailed(500), attempt: 0))
        #expect(MediumUploadRetryPolicy.shouldRetry(error: URLError(.timedOut), attempt: 1))
        #expect(!MediumUploadRetryPolicy.shouldRetry(error: MediumUploadError.uploadTargetFailed(400), attempt: 0))
        #expect(!MediumUploadRetryPolicy.shouldRetry(error: MediumUploadError.uploadTargetFailed(503), attempt: 2))
    }
}
