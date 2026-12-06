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
}

enum ImagePayloadPolicy {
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

#if canImport(UIKit)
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
