import Foundation

struct PostReportTargets: Equatable {
    let post: ReportContentTarget
    let author: ReportContentTarget
}

/// What the viewer may delete and report on a row.
struct PostActionTargets: Equatable {
    /// Only the viewer's own posts, and never through a boost.
    let deletablePostID: String?
    /// `nil` for guests and for the viewer's own posts. A boost reports the
    /// original post and its author, never the boost or the booster.
    let report: PostReportTargets?

    init(post: some PostProtocol, isAuthenticated: Bool, viewerHandle: String?) {
        func isViewer(_ handle: String) -> Bool {
            viewerHandle?.caseInsensitiveCompare(handle) == .orderedSame
        }

        deletablePostID = post.sharedPost == nil && isViewer(post.actor.handle) ? post.id : nil

        let authorID = post.sharedPost?.actor.id ?? post.actor.id
        let authorHandle = post.sharedPost?.actor.handle ?? post.actor.handle
        report = isAuthenticated && !isViewer(authorHandle)
            ? PostReportTargets(
                post: ReportContentTarget(id: post.interactionID, kind: .post, handle: authorHandle),
                author: ReportContentTarget(id: authorID, kind: .actor, handle: authorHandle)
            )
            : nil
    }
}
