import Foundation

/// The text of a draft as the server stores it.
struct ArticleDraftText: Codable, Equatable, Sendable {
    let title: String
    let content: String
    let tags: [String]
}

struct ArticleRemoteDraft: Equatable, Sendable {
    let saved: ArticleSavedDraft
    let text: ArticleDraftText
    /// The content as the server renders it, with the addresses of its images.
    var contentHTML: String?
}

/// Which stored draft a save is meant for.
struct ArticleDraftIdentity: Codable, Equatable, Sendable {
    /// A copy of the text that was sent as a draft of its own without an answer so far.
    struct PendingCopy: Codable, Equatable, Sendable {
        let uuid: String
        let text: ArticleDraftText
    }

    /// Chosen on this device, so that repeating a first save whose answer got lost finds the same
    /// draft instead of creating a second one.
    var uuid = UUID().uuidString.lowercased()
    var id: String?
    /// The revision the text on screen is based on. The server refuses a save based on an older one.
    var revision: Int?
    /// Text that was sent without an answer so far. Finding it on the server means that save worked.
    var unansweredText: ArticleDraftText?
    /// Publishing was requested without an answer so far. The draft is gone if that worked.
    var isPublishUnconfirmed = false
    var pendingCopy: PendingCopy?
}

enum ArticleDraftSaveOutcome: Sendable {
    case saved(ArticleSavedDraft)
    case conflict(currentRevision: Int)
}

enum ArticleDraftPublishOutcome: Sendable {
    case published
    case conflict(currentRevision: Int)
}

/// The server calls of the draft editor. Refusals are thrown.
@MainActor
struct ArticleDraftServices {
    /// `nil` when the draft no longer exists.
    var load: @MainActor (_ id: String) async throws -> ArticleRemoteDraft?
    /// Looks up a draft by the UUID this device chose for it. `nil` when there is none.
    var find: @MainActor (_ uuid: String) async throws -> ArticleRemoteDraft?
    var save: @MainActor (ArticleDraftText, ArticleDraftIdentity) async throws -> ArticleDraftSaveOutcome
    var publish: @MainActor (ArticleSavedDraft, ArticleEditorSnapshot) async throws -> ArticleDraftPublishOutcome
    var attachMedium: @MainActor (_ mediumID: String, _ key: String, _ draftUUID: String) async throws -> Void
    /// The images of a published article. It only fills the preview, so a failure means none.
    var publishedMediumURLs: @MainActor (_ articleID: String, _ markdown: String) async -> ArticleMediumURLs
}
