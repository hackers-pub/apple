import Foundation

enum TimelineRefreshWarning {
    static var localizedMessage: String {
        NSLocalizedString(
            "timeline.refresh.partialWarning",
            comment: "Warning shown when only part of a timeline refresh succeeds"
        )
    }
}

struct TimelineRefreshSnapshot<Edge> {
    let edges: [Edge]
    let pageInfo: TimelinePageInfo
    /// The response came with errors, so rows it lacks may still exist.
    var isPartial = false
}
