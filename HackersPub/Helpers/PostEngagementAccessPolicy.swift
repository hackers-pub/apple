/// How the viewer asked for an action on the bar.
enum PostEngagementTrigger: CaseIterable {
    case tap
    case longPress
    /// The confirmation dialog, or Retry after a failure.
    case confirmed
}

enum PostShareAction: Equatable {
    case toggle
    case confirm
    case viewShares
}

enum PostQuoteAction: Equatable {
    case compose
    case viewQuotes
}

/// Decides what the bar's share and quote buttons do. Whoever may not share or
/// quote, such as a guest, sees the list instead.
enum PostEngagementAccessPolicy {
    static func share(
        _ trigger: PostEngagementTrigger,
        isAllowed: Bool,
        actionsSwapped: Bool,
        confirmsFirst: Bool
    ) -> PostShareAction {
        guard isAllowed else { return .viewShares }
        switch trigger {
        case .confirmed:
            return .toggle
        case .tap where actionsSwapped, .longPress where !actionsSwapped:
            return .viewShares
        case .tap, .longPress:
            return confirmsFirst ? .confirm : .toggle
        }
    }

    static func quote(
        _ trigger: PostEngagementTrigger,
        isAllowed: Bool,
        actionsSwapped: Bool
    ) -> PostQuoteAction {
        guard isAllowed else { return .viewQuotes }
        return (trigger == .longPress) == actionsSwapped ? .compose : .viewQuotes
    }
}
