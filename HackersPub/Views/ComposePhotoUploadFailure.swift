import Foundation

/// A photo that could not be uploaded, and why.
struct ComposePhotoUploadFailure: Error {
    let photoNumber: Int
    let cause: any Error

    var message: String {
        String(
            format: NSLocalizedString(
                "compose.error.photoUpload",
                comment: "Number of the photo that failed to upload, then the cause as a sentence"
            ),
            locale: .current,
            photoNumber,
            UserFacingErrorMapper.map(cause, context: .upload).localizedDescription
        )
    }
}
