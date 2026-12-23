import Foundation

enum ArticleDraftLoadFailure {
    case notFound
    case failed
}

enum ArticleDraftSaveResult: Equatable {
    case saved(String)
    case blocked
    case stale
    case conflict
    case failed
}
