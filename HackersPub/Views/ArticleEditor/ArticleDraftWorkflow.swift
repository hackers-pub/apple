import Foundation
import Observation

/// Saves and publishes one draft without ever overwriting a newer version unasked.
@MainActor
@Observable
final class ArticleDraftWorkflow {
    private(set) var identity = ArticleDraftIdentity()
    /// The revision on the server that this editor has not seen.
    private(set) var conflictingRevision: Int?
    /// Set once anything reached the server, so the draft list has to be loaded again.
    private(set) var hasSaved = false
    private(set) var mediumURLs = ArticleMediumURLs()

    @ObservationIgnored private let services: ArticleDraftServices
    /// A stored draft with this editor's UUID that someone else changed. Kept apart from `identity`,
    /// so that no save reaches it before the author has decided.
    @ObservationIgnored private var foundDraftID: String?

    init(services: ArticleDraftServices = .live) {
        self.services = services
    }

    var hasStoredDraft: Bool {
        identity.id != nil
    }

    /// The draft on the server that a conflict is about.
    var storedDraftID: String? {
        identity.id ?? foundDraftID
    }

    /// Returns `nil` when the draft no longer exists.
    func load(id: String) async throws -> ArticleDraftText? {
        guard let remote = try await services.load(id) else { return nil }
        adopt(remote.saved)
        if let html = remote.contentHTML {
            mediumURLs.learn(fromMarkdown: remote.text.content, renderedHTML: html)
        }
        return remote.text
    }

    func loadPublishedMedia(articleID: String, content: String) async {
        guard !Self.mediumKeys(in: content).isEmpty else { return }
        await mediumURLs.merge(services.publishedMediumURLs(articleID, content))
    }

    func didUpload(_ medium: UploadedMedium) {
        // The app uses the ID of a medium as its key.
        mediumURLs.record(medium.url, forKey: medium.id)
    }

    /// Continues with the identity an interrupted editor had, including the revision it was based on.
    func restore(_ identity: ArticleDraftIdentity, mediumURLs restoredURLs: ArticleMediumURLs? = nil) {
        self.identity = identity
        if let restoredURLs {
            mediumURLs.merge(restoredURLs)
        }
    }

    /// `beforeSending` stores `identity` on the device, so that the app can end at any moment without
    /// forgetting that a request was on its way.
    func save(
        _ text: ArticleDraftText,
        beforeSending: () async -> Void = {}
    ) async -> ArticleMutationResponse<ArticleSavedDraft> {
        if let response = await settleUnansweredRequests() {
            return response
        }
        return await send(text, beforeSending: beforeSending)
    }

    private func send(
        _ text: ArticleDraftText,
        beforeSending: () async -> Void
    ) async -> ArticleMutationResponse<ArticleSavedDraft> {
        let earlierText = identity.unansweredText
        identity.unansweredText = text
        await beforeSending()
        do {
            switch try await services.save(text, identity) {
            case let .saved(draft):
                adopt(draft)
                hasSaved = true
                return .success(draft)
            case let .conflict(revision):
                identity.unansweredText = nil
                if await isOwnUnansweredSave(earlierText, revision: revision) {
                    identity.revision = revision
                    return await send(text, beforeSending: beforeSending)
                }
                conflictingRevision = revision
                return .conflict
            }
        } catch {
            if RequestDelivery.mayHaveSucceeded(after: error) {
                hasSaved = true
            } else {
                identity.unansweredText = earlierText
            }
            return .failure(ArticleErrorMessage.message(for: error))
        }
    }

    /// Finds out what became of earlier requests before anything else is written. Returns a response
    /// when the save must not go ahead.
    private func settleUnansweredRequests() async -> ArticleMutationResponse<ArticleSavedDraft>? {
        do {
            if identity.isPublishUnconfirmed, let id = identity.id {
                guard try await services.load(id) != nil else {
                    // Publishing uses the draft up. Saving again after this warning starts a new one.
                    identity = ArticleDraftIdentity()
                    return .failure(Self.publishUnconfirmedMessage)
                }
                identity.isPublishUnconfirmed = false
            }
            // A first save has no revision, so repeating it would replace whatever is there by now.
            if identity.id == nil, let sentText = identity.unansweredText,
               let remote = try await services.find(identity.uuid) {
                hasSaved = true
                guard remote.text == sentText else {
                    foundDraftID = remote.saved.id
                    conflictingRevision = remote.saved.revision
                    return .conflict
                }
                adopt(remote.saved)
            }
            return nil
        } catch {
            return .failure(ArticleErrorMessage.message(for: error))
        }
    }

    func publish(
        _ draft: ArticleSavedDraft,
        snapshot: ArticleEditorSnapshot,
        beforeSending: () async -> Void = {}
    ) async -> ArticleMutationResponse<Void> {
        identity.isPublishUnconfirmed = true
        await beforeSending()
        do {
            switch try await services.publish(draft, snapshot) {
            case .published:
                return .success(())
            case let .conflict(revision):
                identity.isPublishUnconfirmed = false
                conflictingRevision = revision
                return .conflict
            }
        } catch where RequestDelivery.mayHaveSucceeded(after: error) {
            _ = UserFacingErrorMapper.map(error, context: .articleEditor) // Logs it.
            return .failure(Self.publishUnconfirmedMessage)
        } catch {
            identity.isPublishUnconfirmed = false
            return .failure(ArticleErrorMessage.message(for: error))
        }
    }

    private static var publishUnconfirmedMessage: String {
        NSLocalizedString("article.publishUnconfirmed", comment: "The article may have been published")
    }

    func attachMedium(_ mediumID: String, key: String) async throws {
        try await services.attachMedium(mediumID, key, identity.uuid)
    }

    // MARK: - Conflict

    func dismissConflict() {
        conflictingRevision = nil
    }

    /// The next save replaces the version on the server that the author was told about. A version
    /// even newer than that is another conflict.
    func overwriteOnNextSave(revision: Int) {
        if identity.id == nil {
            identity.id = foundDraftID
        }
        identity.revision = revision
        identity.unansweredText = nil
        conflictingRevision = nil
    }

    /// Stores `text` as a new draft and leaves the one on the server alone.
    /// Returns whether every image could be attached to the copy.
    func saveCopy(
        _ text: ArticleDraftText,
        beforeSending: () async -> Void = {}
    ) async -> (
        response: ArticleMutationResponse<ArticleSavedDraft>,
        hasAllImages: Bool
    ) {
        let original = (identity: identity, foundDraftID: foundDraftID)
        // Repeating a copy whose answer got lost must find that copy instead of adding another.
        startCopy(ArticleDraftIdentity(continuing: original.identity.pendingCopy))
        var response = await save(text, beforeSending: beforeSending)
        if case .conflict = response {
            // Someone went on with that copy, so this text needs one of its own.
            startCopy(ArticleDraftIdentity())
            response = await save(text, beforeSending: beforeSending)
        }

        guard case .success = response else {
            let copy = identity
            identity = original.identity
            identity.pendingCopy = copy.unansweredText.map { .init(uuid: copy.uuid, text: $0) }
            foundDraftID = original.foundDraftID
            conflictingRevision = nil
            return (response, true)
        }
        var hasAllImages = true
        for key in Self.mediumKeys(in: text.content) {
            do {
                // Images this app adds use the medium's own ID as their key.
                try await attachMedium(key, key: key)
            } catch {
                hasAllImages = false
            }
        }
        return (response, hasAllImages)
    }

    nonisolated static func mediumKeys(in content: String) -> [String] {
        var seen = Set<String>()
        return content.matches(of: #/hp-medium:([A-Za-z0-9._:/\-]+)/#)
            .map { String($0.output.1) }
            .filter { seen.insert($0).inserted }
    }

    private func startCopy(_ copy: ArticleDraftIdentity) {
        identity = copy
        foundDraftID = nil
        conflictingRevision = nil
    }

    private func adopt(_ draft: ArticleSavedDraft) {
        identity = ArticleDraftIdentity(uuid: draft.uuid, id: draft.id, revision: draft.revision)
        conflictingRevision = nil
        foundDraftID = nil
    }

    private func isOwnUnansweredSave(_ unansweredText: ArticleDraftText?, revision: Int) async -> Bool {
        guard let unansweredText, let id = identity.id else { return false }
        guard let remote = try? await services.load(id) else { return false }
        return remote.saved.revision == revision && remote.text == unansweredText
    }
}

private extension ArticleDraftIdentity {
    init(continuing copy: PendingCopy?) {
        self.init()
        if let copy {
            uuid = copy.uuid
            unansweredText = copy.text
        }
    }
}
