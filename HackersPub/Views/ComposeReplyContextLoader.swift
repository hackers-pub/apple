import Foundation

enum ReplyContextLoadError: LocalizedError {
    case missingPost, missingCursor, inconsistentPost, unsupportedVisibility, paginationLimitExceeded
    case requestFailed(String)

    var errorDescription: String? {
        switch self {
        case let .requestFailed(message):
            return message
        case .missingPost, .missingCursor, .inconsistentPost, .unsupportedVisibility, .paginationLimitExceeded:
            return NSLocalizedString("compose.reply.contextUnavailable", comment: "Reply context unavailable")
        }
    }
}

let replyContextPaginationLimits = (maximumPageCount: 4, maximumMentionCount: 100)

@MainActor
// swiftlint:disable:next cyclomatic_complexity function_body_length
func loadReplyContext(
    postID: String,
    currentViewerHandle: String?,
    isCurrent: () -> Bool,
    fetchPage: (String?) async throws -> ReplyContextPage
) async -> ReplyContextLoadOutcome {
    var cursor: String?
    var visitedCursors = Set<String>()
    var firstPage: ReplyContextPage?
    var mentionedHandles: [String] = []
    let paginationLimitFailure = ReplyContextLoadError.paginationLimitExceeded.localizedDescription

    while true {
        guard !Task.isCancelled, isCurrent() else { return .ignored }

        let page: ReplyContextPage
        do {
            page = try await fetchPage(cursor)
        } catch {
            return !Task.isCancelled && isCurrent()
                ? .failed(error.localizedDescription)
                : .ignored
        }

        guard !Task.isCancelled, isCurrent() else { return .ignored }
        guard page.postID == postID else {
            return .failed(ReplyContextLoadError.inconsistentPost.localizedDescription)
        }
        guard isSupportedCreateNoteVisibility(page.visibility) else {
            return .failed(ReplyContextLoadError.unsupportedVisibility.localizedDescription)
        }

        if let firstPage {
            guard page.visibility == firstPage.visibility,
                  normalizedMentionHandle(page.authorHandle) == normalizedMentionHandle(firstPage.authorHandle)
            else {
                return .failed(ReplyContextLoadError.inconsistentPost.localizedDescription)
            }
        } else {
            firstPage = page
        }

        let loadedPageCount = visitedCursors.count + 1
        let totalMentionCount = mentionedHandles.count + page.mentionHandles.count
        guard totalMentionCount <= replyContextPaginationLimits.maximumMentionCount else {
            return .failed(paginationLimitFailure)
        }
        mentionedHandles.append(contentsOf: page.mentionHandles)
        guard page.hasNextPage else { break }
        guard let nextCursor = page.endCursor,
              !nextCursor.isEmpty,
              visitedCursors.insert(nextCursor).inserted
        else {
            return .failed(ReplyContextLoadError.missingCursor.localizedDescription)
        }
        guard loadedPageCount < replyContextPaginationLimits.maximumPageCount else {
            return .failed(paginationLimitFailure)
        }
        cursor = nextCursor
    }

    guard let firstPage else {
        return .failed(ReplyContextLoadError.inconsistentPost.localizedDescription)
    }

    return .loaded(
        ReplyContext(
            postID: postID,
            visibility: firstPage.visibility,
            authorHandle: firstPage.authorHandle,
            mentionHandles: orderedMentionHandles(
                authorHandle: firstPage.authorHandle,
                mentionedHandles: mentionedHandles,
                excludingHandle: currentViewerHandle
            )
        )
    )
}
