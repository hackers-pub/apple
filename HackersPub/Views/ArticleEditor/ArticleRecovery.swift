import Foundation
import Observation
import UIKit

/// The recovery file of one article editor and the question about what an earlier editor left.
@MainActor
@Observable
final class ArticleRecovery {
    typealias Draft = RecoveryDraft<ArticleRecoveryContent>

    /// The account the editor works for. `nil` while it is not known.
    private(set) var accountID: String?
    private(set) var isReady = false
    /// Unsaved text of an earlier editor, until the author has decided about it.
    private(set) var offer: Draft?
    private var isRestoring = false
    @ObservationIgnored private let autosaver: RecoveryDraftAutosaver<ArticleRecoveryContent>

    init(
        store: RecoveryDraftStore,
        currentAccountID: @escaping @MainActor () -> String? = { RecoveryAccount.currentID }
    ) {
        autosaver = RecoveryDraftAutosaver(
            store: store,
            isAccountCurrent: { currentAccountID() == $0 }
        )
    }

    /// The file must not change before the author has decided about the older text, nor before that
    /// text is back in the editor.
    var canSave: Bool {
        isReady && offer == nil && !isRestoring
    }

    /// Call again when the account becomes known later. Only the first account counts.
    func open(accountID: String?, context: RecoveryDraftKey.Context) async {
        if self.accountID == nil, let accountID {
            self.accountID = accountID
            offer = await autosaver.open(RecoveryDraftKey(accountID: accountID, context: context))
        }
        isReady = true
    }

    func restore(
        loadThumbnail: @MainActor (Data) async -> UIImage? = { await ImagePayloadPolicy.loadThumbnail(from: $0) },
        apply: @MainActor (ArticleRecoveryContent, [ArticlePhotoAttachment]) -> Void
    ) async {
        guard let draft = offer else { return }
        isRestoring = true
        offer = nil
        defer { isRestoring = false }

        var photos: [ArticlePhotoAttachment] = []
        for photo in draft.content.photos {
            guard let data = draft.images[photo.id], let image = await loadThumbnail(data) else { continue }
            photos.append(
                ArticlePhotoAttachment(
                    id: photo.id,
                    data: data,
                    image: image,
                    alt: photo.alt,
                    uploadedMediumID: photo.mediumID
                )
            )
        }
        apply(draft.content, photos)
    }

    func discardOffer(replacingWith draft: Draft?) {
        offer = nil
        save(draft)
    }

    func schedule(_ makeDraft: @escaping @MainActor () -> Draft?) {
        guard canSave else { return }
        autosaver.schedule(makeDraft)
    }

    func save(_ draft: Draft?) {
        guard canSave else { return }
        autosaver.save(draft)
    }

    /// Saves and waits for it, right before a request that must not be repeated blindly.
    func store(_ draft: Draft?) async {
        guard canSave else { return }
        autosaver.save(draft)
        await autosaver.waitUntilIdle()
    }

    func move(to context: RecoveryDraftKey.Context) {
        autosaver.move(to: context)
    }

    func finish() {
        autosaver.finish()
    }
}
