import CoreGraphics
import Foundation
@testable import HackersPub
import ImageIO
import Testing
import UniformTypeIdentifiers

struct ImagePayloadPolicyTests {
    struct Still: CustomTestStringConvertible {
        let testDescription: String
        let data: Data
        let contentType: String
    }

    struct Animation: CustomTestStringConvertible {
        let testDescription: String
        let data: Data
        let contentType: String
        let dictionary: String
        let loopCount: String
        let delay: String
    }

    static let stills = [
        Still(testDescription: "JPEG", data: ImagePayloadPolicyFixtures.jpeg, contentType: "image/jpeg"),
        Still(testDescription: "HEIC", data: ImagePayloadPolicyFixtures.heic, contentType: "image/jpeg"),
        Still(testDescription: "PNG", data: ImagePayloadPolicyFixtures.png, contentType: "image/png")
    ]

    static let animations = [
        Animation(
            testDescription: "GIF",
            data: ImagePayloadPolicyFixtures.animatedGIF,
            contentType: "image/gif",
            dictionary: kCGImagePropertyGIFDictionary as String,
            loopCount: kCGImagePropertyGIFLoopCount as String,
            delay: kCGImagePropertyGIFUnclampedDelayTime as String
        ),
        Animation(
            testDescription: "PNG",
            data: ImagePayloadPolicyFixtures.animatedPNG,
            contentType: "image/png",
            dictionary: kCGImagePropertyPNGDictionary as String,
            loopCount: kCGImagePropertyAPNGLoopCount as String,
            delay: kCGImagePropertyAPNGUnclampedDelayTime as String
        ),
        Animation(
            testDescription: "WebP",
            data: ImagePayloadPolicyFixtures.animatedWebP,
            contentType: "image/webp",
            dictionary: kCGImagePropertyWebPDictionary as String,
            loopCount: kCGImagePropertyWebPLoopCount as String,
            delay: kCGImagePropertyWebPUnclampedDelayTime as String
        )
    ]

    // MARK: - Privacy

    @Test(arguments: stills)
    func stillUploadsCarryNoLocationOrCameraData(still: Still) throws {
        let original = try ImageProbe(still.data)
        try #require(original.dictionary(kCGImagePropertyGPSDictionary)?["Latitude"] as? Double == 37.5665)
        try #require(original.dictionary(kCGImagePropertyMakerAppleDictionary) != nil)
        try #require(original.dictionary(kCGImagePropertyTIFFDictionary)?["Make"] as? String == "SENTINEL-MAKE")

        let payload = try ImagePayloadPolicy.uploadPayload(from: still.data)

        #expect(payload.contentType == still.contentType)
        try expectNoPrivateMetadata(in: payload.data)
    }

    @Test(arguments: animations)
    func animatedUploadsCarryNoMetadataOrComments(animation: Animation) throws {
        try #require(animation.data.contains("SENTINEL"))

        let payload = try ImagePayloadPolicy.uploadPayload(from: animation.data)

        #expect(payload.contentType == animation.contentType)
        try expectNoPrivateMetadata(in: payload.data)
    }

    // MARK: - What must survive

    @Test(arguments: stills)
    func orientationIsAppliedToThePixels(still: Still) throws {
        let payload = try ImagePayloadPolicy.uploadPayload(from: still.data)

        let result = try ImageProbe(payload.data)
        #expect(result.size == CGSize(width: 48, height: 64))
        #expect(result.properties[kCGImagePropertyOrientation as String] as? Int ?? 1 == 1)
        // Orientation 6 turns the stored picture a quarter clockwise.
        let quadrants = try result.quadrants()
        #expect(quadrants.topLeft.isClose(to: .blue))
        #expect(quadrants.topRight.isClose(to: .red))
        #expect(quadrants.bottomRight.isClose(to: .green))
        #expect(quadrants.bottomLeft.isClose(to: still.contentType == "image/png" ? .clear : .white))
    }

    @Test(arguments: stills)
    func colorProfileSurvives(still: Still) throws {
        let payload = try ImagePayloadPolicy.uploadPayload(from: still.data)

        let result = try ImageProbe(payload.data)
        #expect(result.properties[kCGImagePropertyProfileName as String] as? String == "Display P3")
    }

    @Test(arguments: animations)
    func framesTimingAndLoopsSurvive(animation: Animation) throws {
        let original = try ImageProbe(animation.data)
        try #require(original.frameCount == 3)

        let payload = try ImagePayloadPolicy.uploadPayload(from: animation.data)

        let result = try ImageProbe(payload.data)
        #expect(result.frameCount == 3)
        #expect(result.container(animation.dictionary)?[animation.loopCount] as? Int == 3)
        for (index, expected) in [0.1, 0.25, 0.4].enumerated() {
            let delay = try #require(
                result.dictionary(animation.dictionary as CFString, index: index)?[animation.delay] as? Double
            )
            #expect(abs(delay - expected) < 0.001)
        }
        // Every frame shows different colours in its corners. Only the PNG fixture is stored rotated,
        // so its lower left corner ends up at the upper left.
        for index in 0 ..< 3 {
            let before = try original.quadrants(index: index)
            let expected = animation.contentType == "image/png" ? before.bottomLeft : before.topLeft
            let actual = try result.quadrants(index: index).topLeft
            #expect(actual.isClose(to: expected), "\(actual) is not \(expected)")
        }
    }

    // MARK: - Size and refusal

    @Test func longEdgeIsCappedAndSmallImagesKeepTheirSize() throws {
        let wide = try makeImage(type: .jpeg, width: 5000, height: 500)

        let capped = try ImageProbe(ImagePayloadPolicy.uploadPayload(from: wide).data)
        #expect(capped.size == CGSize(width: 4096, height: 410))

        let small = try makeImage(type: .jpeg, width: 50, height: 20)
        let kept = try ImageProbe(ImagePayloadPolicy.uploadPayload(from: small).data)
        #expect(kept.size == CGSize(width: 50, height: 20))
    }

    @Test func formatsTheServerRefusesAreConverted() throws {
        let tiff = try makeImage(type: .tiff, width: 50, height: 20)

        #expect(try ImagePayloadPolicy.uploadPayload(from: tiff).contentType == "image/jpeg")
    }

    @Test func unreadableBytesAreRefusedInsteadOfPassedThrough() {
        let webP = ImagePayloadPolicyFixtures.animatedWebP
        let unreadable = [
            Data(),
            Data("not an image GPSLatitude".utf8),
            Data("<svg xmlns=\"http://www.w3.org/2000/svg\"/>".utf8),
            ImagePayloadPolicyFixtures.jpeg.prefix(1200),
            webP.prefix(webP.count - 40)
        ]
        for data in unreadable {
            #expect(throws: ImagePayloadError.invalidImage) {
                try ImagePayloadPolicy.uploadPayload(from: data)
            }
        }
    }

    @Test func animatedWebPThatWouldLoseItsRotationIsRefused() throws {
        var data = ImagePayloadPolicyFixtures.animatedWebP
        let orientationEntry = Data([0x01, 0x12, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01])
        let range = try #require(data.range(of: orientationEntry))
        data[range.upperBound - 1] = 6

        #expect(throws: ImagePayloadError.invalidImage) {
            try ImagePayloadPolicy.uploadPayload(from: data)
        }
    }

    @Test func unknownWebPChunksAreDropped() throws {
        var data = ImagePayloadPolicyFixtures.animatedWebP
        data.append(Data("PRIV".utf8) + Data([6, 0, 0, 0]) + Data("SECRET".utf8))
        let length = UInt32(data.count - 8)
        data.replaceSubrange(4 ..< 8, with: (0 ..< 4).map { UInt8(truncatingIfNeeded: length >> ($0 * 8)) })

        let payload = try ImagePayloadPolicy.uploadPayload(from: data)

        #expect(!payload.data.contains("SECRET"))
        #expect(try ImageProbe(payload.data).frameCount == 3)
    }

    // MARK: - Helpers

    private func expectNoPrivateMetadata(in data: Data) throws {
        for text in ["SENTINEL", "GPS", "Apple iOS", "ns.adobe.com/xap", "x:xmpmeta"] {
            #expect(!data.contains(text), "The upload still contains \(text)")
        }
        let result = try ImageProbe(data)
        for index in 0 ..< result.frameCount {
            #expect(result.dictionary(kCGImagePropertyGPSDictionary, index: index) == nil)
            #expect(result.dictionary(kCGImagePropertyMakerAppleDictionary, index: index) == nil)
            #expect(result.dictionary(kCGImagePropertyIPTCDictionary, index: index) == nil)
            let tiff = result.dictionary(kCGImagePropertyTIFFDictionary, index: index)
            #expect(tiff?["Make"] == nil)
            #expect(tiff?["Model"] == nil)
            let exif = result.dictionary(kCGImagePropertyExifDictionary, index: index)
            #expect(exif?["DateTimeOriginal"] == nil)
            #expect(exif?["LensModel"] == nil)
            #expect(exif?["BodySerialNumber"] == nil)
        }
    }

    private func makeImage(type: UTType, width: Int, height: Int) throws -> Data {
        let context = try #require(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        let image = try #require(context.makeImage())
        let output = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil)
        )
        CGImageDestinationAddImage(destination, image, nil)
        try #require(CGImageDestinationFinalize(destination))
        return output as Data
    }
}

private extension Data {
    func contains(_ text: String) -> Bool {
        range(of: Data(text.utf8)) != nil
    }
}

/// Reads an encoded image back the way a viewer would.
private struct ImageProbe {
    struct Pixel: CustomStringConvertible {
        static let red = Pixel(components: [255, 0, 0, 255])
        static let green = Pixel(components: [0, 255, 0, 255])
        static let blue = Pixel(components: [0, 0, 255, 255])
        static let white = Pixel(components: [255, 255, 255, 255])
        static let clear = Pixel(components: [0, 0, 0, 0])

        let components: [UInt8]

        var description: String {
            "\(components)"
        }

        /// Lossy encoding and the GIF palette move colours a little, never into another quadrant's.
        func isClose(to other: Pixel) -> Bool {
            zip(components, other.components).allSatisfy { abs(Int($0) - Int($1)) < 70 }
        }
    }

    private let source: CGImageSource
    let properties: [String: Any]

    init(_ data: Data) throws {
        source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any])
    }

    var frameCount: Int {
        CGImageSourceGetCount(source)
    }

    var size: CGSize {
        CGSize(
            width: properties[kCGImagePropertyPixelWidth as String] as? Int ?? 0,
            height: properties[kCGImagePropertyPixelHeight as String] as? Int ?? 0
        )
    }

    func container(_ key: String) -> [String: Any]? {
        (CGImageSourceCopyProperties(source, nil) as? [String: Any])?[key] as? [String: Any]
    }

    func dictionary(_ key: CFString, index: Int = 0) -> [String: Any]? {
        (CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [String: Any])?[key as String] as? [String: Any]
    }

    func quadrants(
        index: Int = 0
    ) throws -> (topLeft: Pixel, topRight: Pixel, bottomLeft: Pixel, bottomRight: Pixel) {
        let image = try #require(CGImageSourceCreateImageAtIndex(source, index, nil))
        let (width, height) = (image.width, image.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try #require(CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        func pixel(_ column: Int, _ row: Int) -> Pixel {
            let start = (row * width + column) * 4
            return Pixel(components: Array(bytes[start ..< start + 4]))
        }
        return (
            pixel(width / 4, height / 4),
            pixel(width * 3 / 4, height / 4),
            pixel(width / 4, height * 3 / 4),
            pixel(width * 3 / 4, height * 3 / 4)
        )
    }
}
