import Foundation
import ImageIO
#if canImport(UIKit)
import UIKit
#endif
import UniformTypeIdentifiers

struct ImagePayload: Equatable {
    let data: Data
    let contentType: String
    let uniformTypeIdentifier: String
}

enum ImagePayloadError: Error, Equatable {
    case invalidImage
    case tooManyPixels
    case tooManyBytes
}

enum ImagePayloadPolicy {
    /// The long edge of an uploaded image, in pixels.
    static let maximumUploadPixelSize = 4096
    /// The server's limit for a signed upload.
    static let maximumUploadByteCount = 50 * 1024 * 1024
    private static let jpegQuality = 0.9

    /// Identifies `data` and returns it unchanged. Bytes that leave the device go through
    /// `uploadPayload(from:)` instead.
    static func payload(from data: Data) throws -> ImagePayload {
        guard !data.isEmpty,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              let typeIdentifier = CGImageSourceGetType(source),
              let type = UTType(typeIdentifier as String),
              type.conforms(to: .image),
              let contentType = type.preferredMIMEType
        else {
            throw ImagePayloadError.invalidImage
        }

        return ImagePayload(
            data: data,
            contentType: contentType,
            uniformTypeIdentifier: type.identifier
        )
    }

    /// Re-encodes an image for upload, so that only its pixels, colour profile and animation leave
    /// the device: no location, camera data, maker notes or comments. The original bytes are never
    /// returned; an image that cannot be rewritten is refused.
    ///
    /// The result is always a type the server accepts: PNG, JPEG, GIF or animated WebP.
    static func uploadPayload(from data: Data) throws -> ImagePayload {
        let payload = try strippedPayload(from: data)
        guard payload.data.count <= maximumUploadByteCount else {
            throw ImagePayloadError.tooManyBytes
        }
        return payload
    }

    private static func strippedPayload(from data: Data) throws -> ImagePayload {
        guard !data.isEmpty,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let typeIdentifier = CGImageSourceGetType(source),
              let type = UTType(typeIdentifier as String),
              type.conforms(to: .image)
        else {
            throw ImagePayloadError.invalidImage
        }

        guard CGImageSourceGetCount(source) > 1 else {
            return try stillPayload(from: source, type: type)
        }
        switch type {
        case .gif:
            return try animatedPayload(from: source, type: type, keys: .gif)
        case .png:
            return try animatedPayload(from: source, type: type, keys: .png)
        case .webP:
            return try animatedWebPPayload(from: data, source: source)
        default:
            // Bursts, depth pairs and multi-page files: the primary image is the photo.
            return try stillPayload(from: source, type: type)
        }
    }

    private static func stillPayload(from source: CGImageSource, type: UTType) throws -> ImagePayload {
        let index = CGImageSourceGetPrimaryImageIndex(source)
        let geometry = try ImageGeometry(source: source, index: index)
        let image = try uprightImage(from: source, index: index, geometry: geometry)
        let keepsLosslessPixels = geometry.hasAlpha || [.png, .gif, .bmp].contains(type)
        let outputType: UTType = keepsLosslessPixels ? .png : .jpeg

        return try encode(as: outputType, frameCount: 1) { destination in
            let options = [kCGImageDestinationLossyCompressionQuality: jpegQuality]
            CGImageDestinationAddImage(destination, image, options as CFDictionary)
        }
    }

    private static func animatedPayload(
        from source: CGImageSource,
        type: UTType,
        keys: AnimationKeys
    ) throws -> ImagePayload {
        let frameCount = CGImageSourceGetCount(source)
        return try encode(as: type, frameCount: frameCount) { destination in
            if let loopCount = keys.loopCount(of: source) {
                let properties = [keys.dictionary: [keys.loopCount: loopCount]]
                CGImageDestinationSetProperties(destination, properties as CFDictionary)
            }
            for index in 0 ..< frameCount {
                let geometry = try ImageGeometry(source: source, index: index)
                let image = try uprightImage(from: source, index: index, geometry: geometry)
                let delay = keys.delay(of: source, index: index)
                let properties = [keys.dictionary: [keys.delay: delay, keys.unclampedDelay: delay]]
                CGImageDestinationAddImage(destination, image, properties as CFDictionary)
            }
        }
    }

    private static func animatedWebPPayload(from data: Data, source: CGImageSource) throws -> ImagePayload {
        let geometry = try ImageGeometry(source: source, index: 0)
        guard geometry.longEdge <= maximumUploadPixelSize else {
            throw ImagePayloadError.tooManyPixels
        }
        // Orientation lives in the EXIF block that is about to go, and the frames stay as they are.
        guard !geometry.isRotated,
              let rewritten = MediumUploadWebPContainer.removingMetadata(from: data),
              let result = CGImageSourceCreateWithData(rewritten as CFData, nil),
              CGImageSourceGetCount(result) == CGImageSourceGetCount(source)
        else {
            throw ImagePayloadError.invalidImage
        }
        return ImagePayload(
            data: rewritten,
            contentType: "image/webp",
            uniformTypeIdentifier: UTType.webP.identifier
        )
    }

    /// The pixels as the viewer should see them: rotated upright and within the size limit.
    private static func uprightImage(
        from source: CGImageSource,
        index: Int,
        geometry: ImageGeometry
    ) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(geometry.longEdge, maximumUploadPixelSize),
            kCGImageSourceDecodeRequest: kCGImageSourceDecodeToSDR,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else {
            throw ImagePayloadError.invalidImage
        }
        return image
    }

    private static func encode(
        as type: UTType,
        frameCount: Int,
        addImages: (CGImageDestination) throws -> Void
    ) throws -> ImagePayload {
        let output = NSMutableData()
        guard let contentType = type.preferredMIMEType,
              let destination = CGImageDestinationCreateWithData(
                  output,
                  type.identifier as CFString,
                  frameCount,
                  nil
              )
        else {
            throw ImagePayloadError.invalidImage
        }
        try addImages(destination)
        guard CGImageDestinationFinalize(destination) else {
            throw ImagePayloadError.invalidImage
        }
        return ImagePayload(
            data: output as Data,
            contentType: contentType,
            uniformTypeIdentifier: type.identifier
        )
    }

    private struct ImageGeometry {
        let longEdge: Int
        let isRotated: Bool
        let hasAlpha: Bool

        init(source: CGImageSource, index: Int) throws {
            guard let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? Int,
                  let height = properties[kCGImagePropertyPixelHeight] as? Int,
                  width > 0,
                  height > 0
            else {
                throw ImagePayloadError.invalidImage
            }
            longEdge = max(width, height)
            isRotated = (properties[kCGImagePropertyOrientation] as? Int ?? 1) != 1
            hasAlpha = properties[kCGImagePropertyHasAlpha] as? Bool ?? false
        }
    }

    /// Where ImageIO keeps the timing of each animated format it can write.
    private struct AnimationKeys {
        let dictionary: CFString
        let loopCount: CFString
        let delay: CFString
        let unclampedDelay: CFString

        static var gif: AnimationKeys {
            AnimationKeys(
                dictionary: kCGImagePropertyGIFDictionary,
                loopCount: kCGImagePropertyGIFLoopCount,
                delay: kCGImagePropertyGIFDelayTime,
                unclampedDelay: kCGImagePropertyGIFUnclampedDelayTime
            )
        }

        static var png: AnimationKeys {
            AnimationKeys(
                dictionary: kCGImagePropertyPNGDictionary,
                loopCount: kCGImagePropertyAPNGLoopCount,
                delay: kCGImagePropertyAPNGDelayTime,
                unclampedDelay: kCGImagePropertyAPNGUnclampedDelayTime
            )
        }

        func loopCount(of source: CGImageSource) -> Int? {
            values(in: CGImageSourceCopyProperties(source, nil))?[loopCount] as? Int
        }

        func delay(of source: CGImageSource, index: Int) -> Double {
            let values = values(in: CGImageSourceCopyPropertiesAtIndex(source, index, nil))
            return values?[unclampedDelay] as? Double ?? values?[delay] as? Double ?? 0.1
        }

        private func values(in properties: CFDictionary?) -> [CFString: Any]? {
            (properties as? [CFString: Any])?[dictionary] as? [CFString: Any]
        }
    }

#if canImport(UIKit)
    /// Decodes off the caller's actor.
    @concurrent
    static func loadThumbnail(from data: Data) async -> UIImage? {
        decodedThumbnail(from: data)
    }

    static func decodedThumbnail(from data: Data, maxPixelSize: CGFloat = 640) -> UIImage? {
        guard !data.isEmpty,
              maxPixelSize > 0,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0
        else {
            return nil
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
#endif
}
