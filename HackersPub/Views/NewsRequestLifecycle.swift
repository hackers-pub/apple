import Foundation

enum NewsRequestOutcome: Equatable {
    case success
    case failure(String)
    case cancelled
}

struct NewsAdminLoadState: Equatable {
    private(set) var currentRequestID = 0
    private(set) var hasAttemptedInitialLoad = false
    private(set) var hasLoadedInitial = false
    private(set) var isLoading = false
    private(set) var initialErrorMessage: String?
    private(set) var refreshErrorMessage: String?
    private(set) var actionErrorMessage: String?

    var shouldLoadInitial: Bool {
        !hasLoadedInitial && !isLoading && initialErrorMessage == nil
    }

    var showsInitialFailure: Bool {
        hasAttemptedInitialLoad && !hasLoadedInitial && !isLoading && initialErrorMessage != nil
    }

    @discardableResult
    mutating func begin() -> Int {
        currentRequestID += 1
        isLoading = true

        if hasLoadedInitial {
            refreshErrorMessage = nil
        } else {
            hasAttemptedInitialLoad = true
            initialErrorMessage = nil
        }

        return currentRequestID
    }

    func isCurrent(_ requestID: Int) -> Bool {
        requestID == currentRequestID
    }

    mutating func finish(requestID: Int, outcome: NewsRequestOutcome) {
        guard isCurrent(requestID) else { return }

        isLoading = false

        switch outcome {
        case .success:
            hasLoadedInitial = true
            initialErrorMessage = nil
            refreshErrorMessage = nil
        case let .failure(message):
            if hasLoadedInitial {
                refreshErrorMessage = message
            } else {
                initialErrorMessage = message
            }
        case .cancelled:
            break
        }
    }

    mutating func recordActionFailure(_ message: String) {
        actionErrorMessage = message
    }

    mutating func clearActionError() {
        actionErrorMessage = nil
    }
}

enum NewsModerationFailure: Equatable {
    case missingResult
    case notAuthenticated
    case notAuthorized
    case request(UserFacingError)

    var canRetry: Bool {
        switch self {
        case .missingResult:
            return true
        case .notAuthenticated, .notAuthorized:
            return false
        case let .request(error):
            return error.isRetryable
        }
    }

    var revokesModeratorAffordances: Bool {
        switch self {
        case .notAuthenticated, .notAuthorized:
            return true
        case .missingResult, .request:
            return false
        }
    }

    var message: String {
        switch self {
        case .missingResult:
            return NSLocalizedString("news.moderation.missingResult", comment: "News moderation missing result")
        case .notAuthenticated:
            return NSLocalizedString("news.moderation.notAuthenticated", comment: "News moderation requires sign in")
        case .notAuthorized:
            return NSLocalizedString("news.moderation.notAuthorized", comment: "News moderation requires a moderator")
        case let .request(error):
            return error.localizedDescription
        }
    }
}

struct NewsModerationPresentationState: Equatable {
    private(set) var isModerator: Bool
    private(set) var error: NewsModerationFailure?

    init(isModerator: Bool = false) {
        self.isModerator = isModerator
    }

    mutating func updateModeratorStatus(_ isModerator: Bool) {
        self.isModerator = isModerator
    }

    mutating func record(_ failure: NewsModerationFailure) {
        error = failure
        if failure.revokesModeratorAffordances {
            isModerator = false
        }
    }

    mutating func clearError() {
        error = nil
    }
}
