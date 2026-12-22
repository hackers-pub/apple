import Apollo
import Foundation

struct ArticleTranslation: Equatable, Sendable {
    let language: String
    let title: String
    let content: String
    let toc: [ArticleTOCItem]
    /// While this is set, `title` and `content` are still the original's.
    let isInProgress: Bool
}

enum ArticleTranslationFailure: LocalizedError, Equatable {
    case disabledByAuthor
    case sameLanguage
    case unsupportedLanguage
    case signInRequired
    /// The server stopped without a translation.
    case failed
    /// Still not ready after the last check.
    case takingLong
    case other(UserFacingError)

    init(_ error: any Error) {
        self = error as? Self ?? .other(UserFacingErrorMapper.map(error, context: .translation))
    }

    var errorDescription: String? {
        switch self {
        case .disabledByAuthor:
            NSLocalizedString("article.translation.error.disabled", comment: "The author turned translation off")
        case .sameLanguage:
            NSLocalizedString("article.translation.error.sameLanguage", comment: "Already in this language")
        case .unsupportedLanguage:
            NSLocalizedString("article.translation.error.unsupported", comment: "Language not supported")
        case .signInRequired:
            NSLocalizedString("article.translation.error.signIn", comment: "Sign in to request a translation")
        case .failed:
            NSLocalizedString("article.translation.error.failed", comment: "Translation failed")
        case .takingLong:
            NSLocalizedString("article.translation.error.takingLong", comment: "Translation is not ready yet")
        case let .other(error):
            error.errorDescription
        }
    }

    var isRetryable: Bool {
        switch self {
        case .failed, .takingLong: true
        case .disabledByAuthor, .sameLanguage, .unsupportedLanguage, .signInRequired: false
        case let .other(error): error.isRetryable
        }
    }
}

/// The requests and the clock behind `ArticleTranslationModel`.
struct ArticleTranslationService {
    /// The version closest to a language, finished or not.
    var fetch: @MainActor (_ articleID: String, _ language: String) async throws -> ArticleTranslation?
    /// Asks for a translation. Throws `ArticleTranslationFailure` for a refusal.
    var request: @MainActor (_ articleID: String, _ language: String) async throws -> Void
    var sleep: @MainActor (Duration) async throws -> Void

    static let live = Self(
        fetch: fetchTranslation,
        request: requestTranslation,
        sleep: { try await Task.sleep(for: $0) }
    )

    @MainActor
    private static func fetchTranslation(articleID: String, language: String) async throws -> ArticleTranslation? {
        let response = try await apolloClient.fetch(
            query: HackersPub.ArticleTranslationQuery(id: articleID, language: language),
            cachePolicy: .networkOnly
        )
        if let errors = response.errors, !errors.isEmpty {
            throw ServiceResponseError.graphQL(errors)
        }
        guard let article = response.data?.node?.asArticle else {
            throw ServiceResponseError.notFound
        }
        return article.contents.first.map { content in
            ArticleTranslation(
                language: content.language,
                title: content.title,
                content: content.content,
                toc: ArticleTOCParser.parse(content.toc),
                isInProgress: content.beingTranslated
            )
        }
    }

    @MainActor
    private static func requestTranslation(articleID: String, language: String) async throws {
        let mutation = HackersPub.RequestArticleTranslationMutation(articleId: articleID, targetLanguage: language)
        let result = try await apolloClient.payload(of: mutation).requestArticleTranslation
        if result.asRequestArticleTranslationPayload != nil { return }
        throw refusal(
            isNotAuthenticated: result.asNotAuthenticatedError != nil,
            notAllowedReason: result.asLlmTranslationNotAllowedError?.reason.rawValue,
            invalidInputPath: result.asInvalidInputError?.inputPath
        )
    }

    /// Maps the mutation's three typed errors.
    static func refusal(
        isNotAuthenticated: Bool,
        notAllowedReason: String?,
        invalidInputPath: String?
    ) -> any Error {
        if isNotAuthenticated { return ArticleTranslationFailure.signInRequired }
        if let notAllowedReason {
            return notAllowedReason == HackersPub.LlmTranslationNotAllowedReason.sameLanguage.rawValue
                ? ArticleTranslationFailure.sameLanguage
                : ArticleTranslationFailure.disabledByAuthor
        }
        return switch invalidInputPath {
        case "targetLanguage": ArticleTranslationFailure.unsupportedLanguage
        case "articleId": ArticleTranslationFailure(ServiceResponseError.notFound)
        default:
            ServiceResponseError(invalidInputPath: invalidInputPath, isNotAuthenticated: false)
        }
    }
}
