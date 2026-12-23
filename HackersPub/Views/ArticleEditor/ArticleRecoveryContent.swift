import Foundation

/// Unsaved article edits as they are kept on the device.
struct ArticleRecoveryContent: Codable, Equatable, Sendable {
    struct Photo: Codable, Equatable, Sendable {
        let id: UUID
        let alt: String
        let mediumID: String?
    }

    let text: ArticleDraftText
    /// `nil` when the slug follows the title.
    let customSlug: String?
    /// `nil` when the language is detected.
    let selectedLanguage: String?
    let allowLlmTranslation: Bool
    let identity: ArticleDraftIdentity
    let photos: [Photo]
    /// Absent in files written before the preview showed uploaded images.
    var mediumURLs: ArticleMediumURLs?
}
