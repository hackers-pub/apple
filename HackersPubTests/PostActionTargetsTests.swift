@testable import HackersPub
import Testing

struct PostActionTargetsTests {
    private let stats = StubPostEngagementStats(replies: 0, reactions: 0, shares: 0, quotes: 0)
    private let author = "@actor@example.com"

    @Test func theAuthorDeletesTheirPostAndCannotReportIt() {
        let post = StubEngagementPost(id: "post", engagementStats: stats)
        let targets = PostActionTargets(post: post, isAuthenticated: true, viewerHandle: "@Actor@Example.com")
        #expect(targets.deletablePostID == "post")
        #expect(targets.report == nil)
    }

    @Test func othersReportThePostAndItsAuthor() {
        let post = StubEngagementPost(id: "post", engagementStats: stats)
        let targets = PostActionTargets(post: post, isAuthenticated: true, viewerHandle: "@bob@example.com")
        #expect(targets.deletablePostID == nil)
        #expect(targets.report == PostReportTargets(
            post: ReportContentTarget(id: "post", kind: .post, handle: author),
            author: ReportContentTarget(id: "actor", kind: .actor, handle: author)
        ))
    }

    @Test func aBoostReportsTheOriginalAndIsNeverDeleted() {
        let original = StubEngagementPost(id: "original", engagementStats: stats)
        let boost = StubEngagementPost(id: "boost", sharedPost: original, engagementStats: stats)
        #expect(
            PostActionTargets(post: boost, isAuthenticated: true, viewerHandle: "@bob@example.com").report?.post.id
                == "original"
        )
        #expect(
            PostActionTargets(post: boost, isAuthenticated: true, viewerHandle: author).deletablePostID == nil
        )
    }

    @Test func guestsGetNeither() {
        let post = StubEngagementPost(id: "post", engagementStats: stats)
        let targets = PostActionTargets(post: post, isAuthenticated: false, viewerHandle: nil)
        #expect(targets == PostActionTargets(post: post, isAuthenticated: false, viewerHandle: "@bob@example.com"))
        #expect(targets.deletablePostID == nil)
        #expect(targets.report == nil)
    }
}
