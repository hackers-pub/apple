import Foundation

/// Why a note cannot be published yet.
enum ComposePublishBlocker: Equatable {
    case empty
    case replyContext
    case visibility
    case quotePolicy
    case missingAltText
    case unreviewedAltText

    /// What the author can do about it. `nil` when the screen already makes that obvious.
    var message: String? {
        switch self {
        case .empty, .replyContext:
            nil
        case .visibility:
            NSLocalizedString("compose.blocker.visibility", comment: "Default visibility unknown; asks for a choice")
        case .quotePolicy:
            NSLocalizedString("compose.blocker.quotePolicy", comment: "Default quote policy unknown; asks for a choice")
        case .missingAltText:
            NSLocalizedString("compose.blocker.missingAltText", comment: "A photo has no alt text")
        case .unreviewedAltText:
            NSLocalizedString("compose.blocker.unreviewedAltText", comment: "Generated alt text was not checked yet")
        }
    }
}
