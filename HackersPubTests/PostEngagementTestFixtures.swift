@testable import HackersPub

struct StubPostEngagementStats: EngagementStatsProtocol {
    let replies: Int
    let reactions: Int
    let shares: Int
    let quotes: Int
}

struct StubPostActor: ActorProtocol {
    let id = "actor"
    let name: String? = "Actor"
    let rawName: String? = "Actor"
    let handle = "@actor@example.com"
    let avatarUrl = ""
}

struct StubPostMedium: MediaProtocol {
    let url: String
    let thumbnailUrl: String?
    let alt: String?
    let width: Int?
    let height: Int?
    let mimeType: String
    let sensitive: Bool
}

struct StubPostQuote: QuotedPostProtocol {
    let id: String
    let name: String?
    let published: String
    let content: String
    let summary: String?
    let excerpt: String
    let url: String?
    let sensitive: Bool
    let visibility: PostVisibilityKind
    let actor: StubPostActor
    let media: [StubPostMedium]
}

final class StubEngagementPost: PostProtocol, ReactionCapablePostProtocol {
    let id: String
    let name: String?
    let published = "2026-07-12T00:00:00Z"
    let content: String
    let actor = StubPostActor()
    let media: [StubPostMedium] = []
    let summary: String?
    let excerpt = "content"
    let url: String? = nil
    let iri: String
    let sharedPost: StubEngagementPost?
    let quotedPost: StubPostQuote?
    let engagementStats: StubPostEngagementStats
    let viewerHasShared: Bool
    let viewerHasBookmarked: Bool
    let viewerCanShare: Bool
    let viewerCanQuote: Bool
    let viewerCanReply: Bool
    let sensitive: Bool
    let visibility: PostVisibilityKind
    let poll: PollSnapshot?
    let mentionedHandles: [String] = []
    let isArticle: Bool
    let reactionGroupsSnapshot: [ReactionGroupSnapshot]

    init(
        id: String,
        name: String? = nil,
        content: String = "content",
        summary: String? = nil,
        sharedPost: StubEngagementPost? = nil,
        quotedPost: StubPostQuote? = nil,
        engagementStats: StubPostEngagementStats = StubPostEngagementStats(replies: 0, reactions: 0, shares: 0, quotes: 0),
        viewerHasShared: Bool = false,
        viewerHasBookmarked: Bool = false,
        viewerCanInteract: Bool = true,
        sensitive: Bool = false,
        visibility: PostVisibilityKind = .public,
        poll: PollSnapshot? = nil,
        isArticle: Bool = false,
        reactionGroups: [ReactionGroupSnapshot] = []
    ) {
        self.id = id
        self.name = name
        self.content = content
        self.summary = summary
        iri = "https://example.com/\(id)"
        self.sharedPost = sharedPost
        self.quotedPost = quotedPost
        self.engagementStats = engagementStats
        self.viewerHasShared = viewerHasShared
        self.viewerHasBookmarked = viewerHasBookmarked
        viewerCanShare = viewerCanInteract
        viewerCanQuote = viewerCanInteract
        viewerCanReply = viewerCanInteract
        self.sensitive = sensitive
        self.visibility = visibility
        self.poll = poll
        self.isArticle = isArticle
        reactionGroupsSnapshot = reactionGroups
    }
}
