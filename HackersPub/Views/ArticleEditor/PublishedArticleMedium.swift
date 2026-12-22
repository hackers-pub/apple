import Apollo
import Foundation

struct PublishedArticleEditTarget: Equatable {
    let articleId: String
    let articleSourceId: String
}

struct ArticleSourceMediumAttachment: Equatable {
    let articleSourceId: String
    let mediumId: String
    let key: String

    var mutation: HackersPub.AttachArticleSourceMediumMutation {
        HackersPub.AttachArticleSourceMediumMutation(
            articleSourceId: articleSourceId,
            mediumId: mediumId,
            key: .some(key)
        )
    }
}

typealias ArticleSourceMediumMutationPerformer = @MainActor (
    HackersPub.AttachArticleSourceMediumMutation
) async throws -> String

final class ArticleSourceMediumDispatcher: Sendable {
    static let live = ArticleSourceMediumDispatcher { mutation in
        let response = try await apolloClient.perform(mutation: mutation)
        if let error = response.errors?.first {
            throw MediumUploadError.server(error.localizedDescription)
        }

        let result = response.data?.attachArticleSourceMedium
        if let payload = result?.asAttachArticleSourceMediumPayload {
            return payload.key
        }
        if let invalid = result?.asInvalidInputError {
            throw MediumUploadError.invalidInput(invalid.inputPath)
        }
        if result?.asNotAuthenticatedError != nil {
            throw MediumUploadError.notAuthenticated
        }
        if let notAuthorized = result?.asNotAuthorizedError {
            throw MediumUploadError.server(notAuthorized.notAuthorized)
        }
        throw MediumUploadError.missingPayload("attach")
    }

    private let perform: ArticleSourceMediumMutationPerformer

    init(perform: @escaping ArticleSourceMediumMutationPerformer) {
        self.perform = perform
    }

    @MainActor
    func attach(_ request: ArticleSourceMediumAttachment) async throws -> String {
        try await perform(request.mutation)
    }
}

@MainActor
func attachPublishedArticleMedium(
    target: PublishedArticleEditTarget,
    mediumId: String,
    key: String,
    attach: (ArticleSourceMediumAttachment) async throws -> String,
    insertMarkdown: (String) -> Void
) async throws {
    let attachedKey = try await attach(
        ArticleSourceMediumAttachment(
            articleSourceId: target.articleSourceId,
            mediumId: mediumId,
            key: key
        )
    )
    insertMarkdown(attachedKey)
}
