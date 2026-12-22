import Foundation

enum ArticleDraftLoadOutcome: Equatable {
    case loaded
    case notFound
    case failed

    static func resolve(hasResponseErrors: Bool, hasDraft: Bool) -> Self {
        if hasResponseErrors {
            return .failed
        }
        return hasDraft ? .loaded : .notFound
    }
}

enum ArticleDraftLoadFailure {
    case notFound
    case failed
}

enum ArticleDraftSaveResult: Equatable {
    case saved(String)
    case blocked
    case stale
    case failed
}

enum ArticleMediaDraftPreparation: Equatable {
    case titleRequired
    case ready(title: String, content: String)

    static func prepare(title: String, content: String) -> Self {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .titleRequired
        }
        return .ready(title: title, content: content)
    }
}
