import Apollo
import ApolloAPI
import Foundation

extension ArticleDraftServices {
    static let live = ArticleDraftServices(
        load: { id in
            let response = try await apolloClient.fetch(
                query: HackersPub.ArticleDraftQuery(id: id),
                cachePolicy: .networkOnly
            )
            if let errors = response.errors, !errors.isEmpty {
                throw ServiceResponseError.graphQL(errors)
            }
            return (response.data?.articleDraft?.fragments.articleDraftFields).map(ArticleRemoteDraft.init)
        },
        find: { uuid in
            var cursor: String?
            repeat {
                let response = try await apolloClient.fetch(
                    query: HackersPub.ArticleDraftsQuery(after: cursor.map { .some($0) } ?? .none, first: 50),
                    cachePolicy: .networkOnly
                )
                if let errors = response.errors, !errors.isEmpty {
                    throw ServiceResponseError.graphQL(errors)
                }
                guard let data = response.data else { throw ServiceResponseError.unexpectedResponse }
                guard let drafts = data.viewer?.articleDrafts else { throw ServiceResponseError.notAuthenticated }
                let page = drafts.edges.map(\.node.fragments.articleDraftFields)
                if let draft = page.first(where: { $0.uuid.lowercased() == uuid.lowercased() }) {
                    return ArticleRemoteDraft(draft)
                }
                let next = drafts.pageInfo.hasNextPage ? drafts.pageInfo.endCursor : nil
                // An unfinished search must not look like a missing draft.
                guard next != cursor || next == nil else { throw ServiceResponseError.unexpectedResponse }
                cursor = next
            } while cursor != nil
            return nil
        },
        save: { text, identity in
            let result = try await apolloClient.payload(
                of: saveMutation(text: text, identity: identity)
            ).saveArticleDraft
            if let draft = result.asSaveArticleDraftPayload?.draft.fragments.articleDraftFields {
                return .saved(ArticleRemoteDraft(draft).saved)
            }
            if let conflict = result.asArticleDraftConflictError {
                return .conflict(currentRevision: conflict.currentRevision)
            }
            throw ServiceResponseError(
                invalidInputPath: result.asInvalidInputError?.inputPath,
                isNotAuthenticated: result.asNotAuthenticatedError != nil,
                isNotAllowed: result.asOrganizationPermissionError != nil
            )
        },
        publish: { draft, snapshot in
            let result = try await apolloClient.payload(
                of: publishMutation(draft: draft, snapshot: snapshot)
            ).publishArticleDraft
            if result.asPublishArticleDraftPayload != nil {
                return .published
            }
            if let conflict = result.asArticleDraftConflictError {
                return .conflict(currentRevision: conflict.currentRevision)
            }
            throw ServiceResponseError(
                invalidInputPath: result.asInvalidInputError?.inputPath,
                isNotAuthenticated: result.asNotAuthenticatedError != nil,
                isNotAllowed: result.asOrganizationPermissionError != nil || result.asActorSuspendedError != nil
            )
        },
        attachMedium: { mediumID, key, draftUUID in
            let result = try await apolloClient.payload(
                of: HackersPub.AttachArticleDraftMediumMutation(
                    draftId: draftUUID,
                    mediumId: mediumID,
                    key: .some(key)
                )
            ).attachArticleDraftMedium
            guard result.asAttachArticleDraftMediumPayload == nil else { return }
            throw ServiceResponseError(
                invalidInputPath: result.asInvalidInputError?.inputPath,
                isNotAuthenticated: result.asNotAuthenticatedError != nil
            )
        },
        publishedMediumURLs: { articleID, markdown in
            var mediumURLs = ArticleMediumURLs()
            let response = try? await apolloClient.fetch(
                query: HackersPub.PostDetailQuery(id: articleID, repliesAfter: nil),
                cachePolicy: .cacheFirst
            )
            let contents = response?.data?.node?.asArticle?.contents ?? []
            if let content = contents.first(where: { $0.rawContent == markdown }) {
                mediumURLs.learn(fromMarkdown: markdown, renderedHTML: content.content)
            }
            return mediumURLs
        }
    )

    /// The server accepts an ID or a UUID, not both, and a revision only for a draft that exists.
    static func saveMutation(
        text: ArticleDraftText,
        identity: ArticleDraftIdentity
    ) -> HackersPub.SaveArticleDraftMutation {
        HackersPub.SaveArticleDraftMutation(
            title: text.title,
            content: text.content,
            tags: text.tags,
            id: identity.id.map { .some($0) } ?? .none,
            uuid: identity.id == nil ? .some(identity.uuid) : .none,
            revision: identity.revision.map { .some(Int32($0)) } ?? .none
        )
    }

    static func publishMutation(
        draft: ArticleSavedDraft,
        snapshot: ArticleEditorSnapshot
    ) -> HackersPub.PublishArticleDraftMutation {
        HackersPub.PublishArticleDraftMutation(
            id: draft.id,
            slug: snapshot.slug,
            language: snapshot.language,
            allowLlmTranslation: .some(snapshot.allowLlmTranslation),
            revision: .some(Int32(draft.revision))
        )
    }
}

private extension ArticleRemoteDraft {
    init(_ draft: HackersPub.ArticleDraftFields) {
        self.init(
            saved: ArticleSavedDraft(id: draft.id, uuid: draft.uuid, revision: Int(draft.revision)),
            text: ArticleDraftText(title: draft.title, content: draft.content, tags: draft.tags),
            contentHTML: draft.contentHtml
        )
    }
}
