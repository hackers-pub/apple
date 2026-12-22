@testable import HackersPub
import Testing

struct SharedPostQuoteConformanceTests {
    @Test func postDetailSharedCardBuildsACompleteQuotePresentation() throws {
        let quote = StubQuotedPost(
            id: "quote-42",
            name: "Quoted title",
            published: "2026-07-12T10:30:00Z",
            content: "<p>Quoted body</p>",
            summary: "Quoted summary",
            excerpt: "Quoted body",
            url: "https://example.com/quote-42",
            sensitive: true,
            visibility: .unlisted,
            actor: StubActor(
                id: "actor-7",
                name: "Quoted author",
                rawName: "Quoted author",
                handle: "@quoted@example.com",
                avatarUrl: "https://example.com/avatar.png"
            ),
            media: [
                StubMedium(
                    url: "https://example.com/image.png",
                    thumbnailUrl: "https://example.com/thumb.png",
                    alt: "description",
                    width: 640,
                    height: 480,
                    mimeType: "image/png",
                    sensitive: true
                )
            ]
        )
        let sharedPost = StubPost(quotedPost: quote)

        let presentation = try #require(PostDetailQuotePresentation(sharedPost: sharedPost))

        #expect(presentation.id == quote.id)
        #expect(presentation.navigationPostID == quote.id)
        #expect(presentation.name == quote.name)
        #expect(presentation.content == quote.content)
        #expect(presentation.published == quote.published)
        #expect(presentation.actor.id == quote.actor.id)
        #expect(presentation.actor.name == quote.actor.name)
        #expect(presentation.actor.handle == quote.actor.handle)
        #expect(presentation.actor.avatarUrl == quote.actor.avatarUrl)
        #expect(presentation.summary == quote.summary)
        #expect(presentation.excerpt == quote.excerpt)
        #expect(presentation.url == quote.url)
        #expect(presentation.sensitive)
        #expect(presentation.visibility == .unlisted)
        #expect(presentation.media.count == 1)
        #expect(presentation.media[0].mimeType == "image/png")
        #expect(presentation.media[0].sensitive)
        #expect(presentation.media[0].url == quote.media[0].url)
        #expect(presentation.media[0].thumbnailUrl == quote.media[0].thumbnailUrl)
        #expect(presentation.media[0].alt == quote.media[0].alt)
        #expect(presentation.media[0].width == quote.media[0].width)
        #expect(presentation.media[0].height == quote.media[0].height)
    }
}

private struct StubActor: ActorProtocol, Equatable {
    let id: String
    let name: String?
    let rawName: String?
    let handle: String
    let avatarUrl: String
}

private struct StubMedium: MediaProtocol, Equatable {
    let url: String
    let thumbnailUrl: String?
    let alt: String?
    let width: Int?
    let height: Int?
    let mimeType: String
    let sensitive: Bool
}

private struct StubQuotedPost: QuotedPostProtocol, Equatable {
    let id: String
    let name: String?
    let published: String
    let content: String
    let summary: String?
    let excerpt: String
    let url: String?
    let sensitive: Bool
    let visibility: PostVisibilityKind
    let actor: StubActor
    let media: [StubMedium]
}

private struct StubEngagementStats: EngagementStatsProtocol {
    let replies = 0
    let reactions = 0
    let shares = 0
    let quotes = 0
}

private final class StubPost: PostProtocol {
    let id = "shared-1"
    let name: String? = nil
    let published = "2026-07-12T10:00:00Z"
    let content = "<p>Shared body</p>"
    let actor = StubActor(id: "shared-actor", name: nil, rawName: nil, handle: "@shared@example.com", avatarUrl: "")
    let media: [StubMedium] = []
    let summary: String? = nil
    let excerpt = "Shared body"
    let url: String? = nil
    let iri = "https://example.com/shared-1"
    let sharedPost: StubPost? = nil
    let quotedPost: StubQuotedPost?
    let engagementStats = StubEngagementStats()
    let viewerHasShared = false
    let viewerHasBookmarked = false
    let viewerCanShare = true
    let viewerCanQuote = true
    let viewerCanReply = true
    let sensitive = false
    let visibility = PostVisibilityKind.public
    let poll: PollSnapshot? = nil
    let mentionedHandles: [String] = []
    let isArticle = false

    init(quotedPost: StubQuotedPost?) {
        self.quotedPost = quotedPost
    }
}
