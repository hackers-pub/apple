import Foundation

struct ArticleEditSeed: Identifiable {
    let id = UUID()
    let title: String
    let content: String
    let tags: [String]
    let articleId: String
    let articleSourceId: String
    let language: String?
    let allowLlmTranslation: Bool?

    var publishedArticleTarget: PublishedArticleEditTarget {
        PublishedArticleEditTarget(articleId: articleId, articleSourceId: articleSourceId)
    }
}

struct ArticlePendingPhotoSnapshot: Equatable {
    let id: UUID
    let alt: String
}

struct ArticleEditorSnapshot: Equatable {
    let title: String
    let content: String
    let tags: [String]
    let slug: String
    let language: String
    let allowLlmTranslation: Bool
    let pendingPhotos: [ArticlePendingPhotoSnapshot]
    let publishedMediumIDs: [String]
}

struct ArticleEditorChangeTracker {
    private(set) var baseline: ArticleEditorSnapshot?

    mutating func recordBaseline(_ snapshot: ArticleEditorSnapshot) {
        baseline = snapshot
    }

    func hasChanges(comparedTo snapshot: ArticleEditorSnapshot) -> Bool {
        baseline.map { $0 != snapshot } ?? false
    }
}
