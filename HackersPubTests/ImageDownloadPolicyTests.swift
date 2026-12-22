import Foundation
@testable import HackersPub
import Testing
import UniformTypeIdentifiers

struct ImageDownloadPolicyTests {
    @Test func preservesOriginalImageBytesForPhotoLibraryResource() throws {
        let encodedPNG = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8A" +
            "AusB9Y9JZYkAAAAASUVORK5CYII="
        let data = try #require(Data(base64Encoded: encodedPNG))

        let resource = try ImageDownloadService.photoResource(from: data)

        #expect(resource.data == data)
        #expect(resource.uniformTypeIdentifier == UTType.png.identifier)
    }

    @Test func rejectsNonSuccessHTTPDownloadResponses() throws {
        let url = try #require(URL(string: "https://example.com/image.png"))
        let success = try #require(
            HTTPURLResponse(url: url, statusCode: 204, httpVersion: nil, headerFields: nil)
        )
        let failure = try #require(
            HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)
        )

        try ImageDownloadResponsePolicy.validate(success)
        #expect(throws: ImageDownloadServiceError.httpStatus(404)) {
            try ImageDownloadResponsePolicy.validate(failure)
        }
    }
}
