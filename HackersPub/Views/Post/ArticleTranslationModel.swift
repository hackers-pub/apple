import Apollo
import Observation

/// Loads translations of the article on a detail screen.
@MainActor
@Observable
final class ArticleTranslationModel {
    typealias Content = HackersPub.ArticleTranslationQuery.Data.Node.AsArticle.Content
    typealias Fetch = @MainActor (_ articleID: String, _ language: String) async throws -> Content

    private(set) var isLoading = false
    private(set) var isShowingTranslation = false
    private(set) var error: UserFacingError?
    private var translation: Content?

    @ObservationIgnored private(set) var requestedLanguage: String?
    @ObservationIgnored private var loadedLanguage: String?
    @ObservationIgnored private var lastRequest = 0
    @ObservationIgnored private let fetch: Fetch

    init(fetch: @escaping Fetch = ArticleTranslationModel.fetchTranslation) {
        self.fetch = fetch
    }

    /// The translation to show, or `nil` for the original.
    var visibleTranslation: Content? {
        isShowingTranslation ? translation : nil
    }

    var isShowingError: Bool {
        get { error != nil }
        set { if !newValue { error = nil } }
    }

    func translate(articleID: String, to language: String) async {
        if loadedLanguage == language, translation != nil {
            isShowingTranslation = true
            return
        }
        lastRequest += 1
        let request = lastRequest
        requestedLanguage = language
        error = nil
        isLoading = true
        do {
            let content = try await fetch(articleID, language)
            guard request == lastRequest else { return }
            translation = content
            loadedLanguage = language
            isShowingTranslation = true
        } catch {
            guard request == lastRequest else { return }
            if !UserFacingErrorMapper.isCancellation(error) {
                self.error = UserFacingErrorMapper.map(error, context: .translation)
            }
        }
        isLoading = false
    }

    func showOriginal() {
        isShowingTranslation = false
    }

    /// Forgets translations of an article that changed.
    func reset() {
        lastRequest += 1
        translation = nil
        loadedLanguage = nil
        isShowingTranslation = false
        isLoading = false
        error = nil
    }

    private static func fetchTranslation(articleID: String, language: String) async throws -> Content {
        let response = try await apolloClient.fetch(
            query: HackersPub.ArticleTranslationQuery(id: articleID, language: language),
            cachePolicy: .networkOnly
        )
        if let errors = response.errors, !errors.isEmpty {
            throw ServiceResponseError.graphQL(errors)
        }
        guard let content = response.data?.node?.asArticle?.contents.first else {
            throw ServiceResponseError.notFound
        }
        return content
    }
}
