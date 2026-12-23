import ApolloAPI
import Foundation

/// Everything the composer asks of the server, the settings and the rest of the app.
/// Tests replace single members; the app uses `live`.
@MainActor
struct ComposeServices {
    typealias QuotedPost = HackersPub.PostDetailQuery.Data.Node.AsPost
    typealias MentionSuggestion = HackersPub.SearchActorsByHandleQuery.Data.SearchActorsByHandle

    var currentAccount: @MainActor () -> ComposeAccount?
    /// Whose unsaved notes to keep. Known before `currentAccount`, also without a network.
    var recoveryAccountID: @MainActor () -> String?
    /// Loads the account again when it is not there yet. `nil` when that fails.
    var loadAccount: @MainActor () async -> ComposeAccount?
    /// Ties the requests of one action to the session that is live when it starts.
    var sessionBinding: @MainActor () -> AuthRequestCredentialBinding
    var recoveryDrafts: RecoveryDraftStore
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
