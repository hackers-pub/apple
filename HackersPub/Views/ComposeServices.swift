import ApolloAPI
import Foundation

/// Everything the composer asks of the server, the settings and the rest of the app.
/// Tests replace single members; the app uses `live`.
@MainActor
struct ComposeServices {
    typealias QuotedPost = HackersPub.PostDetailQuery.Data.Node.AsPost
    typealias MentionSuggestion = HackersPub.SearchActorsByHandleQuery.Data.SearchActorsByHandle

    var fetchReplyContextPage: @MainActor (_ postID: String, _ cursor: String?) async throws -> ReplyContextPage
    var fetchQuotedPost: @MainActor (_ id: String) async throws -> QuotedPost?
    var searchActors: @MainActor (_ prefix: String) async throws -> [MentionSuggestion]
    var uploadImage: @MainActor (Data) async throws -> UploadedMedium
    var generateAltText: @MainActor (_ mediumNodeID: String, _ language: String, _ context: String) async throws -> String
    var noteDispatcher: ComposeNoteDispatcher
    /// The language the author last picked by hand.
    var rememberedLanguage: @MainActor () -> String?
    var rememberLanguage: @MainActor (String) -> Void
    var publishEvent: @MainActor (PostContentEvent) -> Void
    var refreshTimelines: @MainActor () -> Void
}
