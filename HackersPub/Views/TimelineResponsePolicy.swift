enum TimelineResponseDisposition: Equatable {
    case usable
    case usableWithWarning
    case failure
}

enum TimelineResponsePolicy {
    static func disposition(
        hasConnection: Bool,
        incomingCount: Int,
        hasExistingContent: Bool,
        hasErrors: Bool
    ) -> TimelineResponseDisposition {
        guard hasConnection else { return .failure }
        guard hasErrors else { return .usable }
        return incomingCount > 0 || hasExistingContent ? .usableWithWarning : .failure
    }
}
