import Foundation
import UIKit

/// A picked photo that is known to be uploadable: stripped of metadata, small enough and readable.
struct PreparedPhoto: Sendable {
    let data: Data
    let thumbnail: UIImage

    /// Throws `MediumUploadError` when the photo cannot be uploaded, so that the author hears about it
    /// when adding it. Encoding takes a while for large photos and stays off the main actor.
    @concurrent
    static func prepare(_ original: Data) async throws -> PreparedPhoto {
        let payload = try MediumUploadService.payloadForUpload(of: original)
        guard let thumbnail = ImagePayloadPolicy.decodedThumbnail(from: payload.data) else {
            throw MediumUploadError.invalidImage
        }
        return PreparedPhoto(data: payload.data, thumbnail: thumbnail)
    }
}
