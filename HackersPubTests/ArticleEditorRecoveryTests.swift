import Foundation
@testable import HackersPub
import Testing
import UIKit

@MainActor
struct ArticleEditorRecoveryTests {
    private let rootURL = URL.temporaryDirectory.appending(component: "article-recovery-\(UUID().uuidString)")

    private func recovery() -> ArticleRecovery {
        ArticleRecovery(store: RecoveryDraftStore(rootURL: rootURL), currentAccountID: { "account-1" })
    }

    private func draft(_ content: String) -> ArticleRecovery.Draft {
        let photo = UUID()
        return RecoveryDraft(
            content: ArticleRecoveryContent(
                text: ArticleDraftText(title: "", content: content, tags: []),
                customSlug: nil,
                selectedLanguage: nil,
                allowLlmTranslation: true,
                identity: ArticleDraftIdentity(),
                photos: [.init(id: photo, alt: "", mediumID: nil)]
            ),
            images: [photo: Data([1])]
        )
    }

    @Test func leavingTheAppDuringARestoreKeepsTheOnlyCopy() async {
        let first = recovery()
        await first.open(accountID: "account-1", context: .newArticle)
        await first.store(draft("Unsaved"))

        let second = recovery()
        await second.open(accountID: "account-1", context: .newArticle)
        #expect(second.offer?.content.text.content == "Unsaved")
        var restoredText: String?
        await second.restore(
            loadThumbnail: { _ in
                // The app goes to the background while the editor is still empty.
                #expect(!second.canSave)
                await second.store(nil)
                return UIImage()
            },
            apply: { content, photos in
                restoredText = content.text.content
                #expect(photos.count == 1)
            }
        )
        #expect(restoredText == "Unsaved")
        #expect(second.canSave)

        let third = recovery()
        await third.open(accountID: "account-1", context: .newArticle)
        #expect(third.offer?.content.text.content == "Unsaved")
    }

    @Test func anAccountKnownLaterStillGetsAFile() async {
        let first = recovery()
        await first.open(accountID: nil, context: .newArticle)
        #expect(first.isReady)
        await first.open(accountID: "account-1", context: .newArticle)
        await first.store(draft("Written offline"))

        let second = recovery()
        await second.open(accountID: "account-1", context: .newArticle)
        #expect(second.offer?.content.text.content == "Written offline")
    }
}
