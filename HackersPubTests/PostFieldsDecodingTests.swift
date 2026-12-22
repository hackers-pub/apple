@_spi(Internal) import Apollo
@_spi(Internal) import ApolloAPI
import Foundation
@testable import HackersPub
import Testing

/// Post JSON shaped like the server's answer, for decoding through the generated selections.
enum PostJSON {
    static let emojiGroup = """
    {"__typename": "EmojiReactionGroup", "emoji": "🎉",
     "reactors": {"__typename": "ReactionGroupReactorsConnection", "totalCount": 7, "viewerHasReacted": true}}
    """
    static let customGroup = """
    {"__typename": "CustomEmojiReactionGroup",
     "customEmoji": {"__typename": "CustomEmoji", "id": "party-parrot", "name": "party_parrot",
                     "imageUrl": "https://example.com/party-parrot.png"},
     "reactors": {"__typename": "ReactionGroupReactorsConnection", "totalCount": 2, "viewerHasReacted": false}}
    """

    static func quoted(id: String, visibility: String = "PUBLIC", summary: String = "null") -> String {
        "{\(base(id: id, visibility: visibility, summary: summary))}"
    }

    static func post(
        id: String,
        typename: String = "Note",
        visibility: String = "PUBLIC",
        media: String = "",
        reactionGroups: String = "",
        poll: String? = nil,
        canInteract: Bool = true,
        quotedPost: String = "null",
        sharedPost: String? = "null"
    ) -> String {
        let shared = sharedPost.map { ", \"sharedPost\": \($0)" } ?? ""
        let poll = poll.map { ", \"poll\": \($0)" } ?? ""
        return """
        {\(base(id: id, typename: typename, visibility: visibility, media: media)),
         "viewerHasShared": false, "viewerHasBookmarked": true, "viewerCanShare": \(canInteract),
         "viewerCanQuote": \(canInteract), "viewerCanReply": \(canInteract),
         "engagementStats": {"__typename": "PostEngagementStats", "replies": 1, "reactions": 9, "shares": 2, "quotes": 3},
         "mentions": {"__typename": "PostMentionsConnection", "edges": [
           {"__typename": "PostMentionsConnectionEdge",
            "node": {"__typename": "Actor", "id": "bob", "handle": "@bob@example.com"}}]},
         "reactionGroups": [\(reactionGroups)], "quotedPost": \(quotedPost)\(shared)\(poll)}
        """
    }

    static func object(_ json: String) throws -> JSONObject {
        try JSONSerializationFormat.deserialize(data: Data(json.utf8))
    }

    private static func base(
        id: String,
        typename: String = "Note",
        visibility: String,
        summary: String = "null",
        media: String = ""
    ) -> String {
        // The server never puts the body of a sensitive post in its excerpt.
        let excerpt = summary == "null" ? "\"\"" : summary
        return """
        "__typename": "\(typename)", "id": "\(id)", "name": null, "published": "2026-07-12T10:30:00Z",
        "summary": \(summary), "content": "<p>Body</p>", "excerpt": \(excerpt), "url": "https://example.com/\(id)",
        "iri": "https://example.com/ap/\(id)", "sensitive": true, "rawVisibility": "\(visibility)",
        "actor": {"__typename": "Actor", "id": "ada", "name": "Ada <img alt=\\":wave:\\">", "rawName": "Ada :wave:",
                  "handle": "@ada@example.com", "avatarUrl": "https://example.com/ada.webp"},
        "media": [\(media)]
        """
    }
}

struct PostFieldsDecodingTests {
    @Test func boostedPostsQuoteCarriesURLAndSummary() async throws {
        let quote = PostJSON.quoted(id: "quote", visibility: "UNLISTED", summary: "\"Spoilers\"")
        let original = PostJSON.post(id: "original", quotedPost: quote, sharedPost: nil)
        let node = try await HackersPub.PublicTimelineQuery.Data.PublicTimeline.Edge.Node(
            data: PostJSON.object(PostJSON.post(id: "boost", sharedPost: original))
        )
        let post = node.fragments.postFields
        let boostedQuote = try #require(post.sharedPost?.quotedPost)

        #expect(boostedQuote.url == "https://example.com/quote")
        #expect(boostedQuote.summary == "Spoilers")
        #expect(boostedQuote.excerpt == "Spoilers")
        #expect(post.excerpt.isEmpty)
        #expect(boostedQuote.sensitive)
        #expect(boostedQuote.visibility == .unlisted)
        #expect(boostedQuote.actor.rawName == "Ada :wave:")
        #expect(post.interactionID == "original")
        #expect(post.sharedPost?.interactionID == "original")
        #expect(post.sharedPost?.mentionedHandles == ["@bob@example.com"])
    }

    @Test(arguments: [
        ("PUBLIC", PostVisibilityKind.public), ("UNLISTED", .unlisted), ("FOLLOWERS", .followers),
        ("DIRECT", .direct), ("NONE", .none), ("CIRCLE", .unknown("CIRCLE"))
    ])
    func visibilityMapsFromJSON(rawValue: String, expected: PostVisibilityKind) async throws {
        let post = try await decode(PostJSON.post(id: "post", visibility: rawValue))
        #expect(post.visibility == expected)
    }

    @Test(arguments: [
        ("image/webp", PostMediaKind.image), ("video/mp4", .video), ("application/pdf", .unsupported("application/pdf"))
    ])
    func mediaTypeAndSensitivityMapFromJSON(mimeType: String, expected: PostMediaKind) async throws {
        let media = """
        {"__typename": "PostMedium", "url": "https://example.com/file", "thumbnailUrl": null, "alt": "Alt",
         "height": 480, "width": 640, "type": "\(mimeType)", "sensitive": true}
        """
        let medium = try #require(try await decode(PostJSON.post(id: "post", media: media)).media.first)

        #expect(medium.mimeType == mimeType)
        #expect(PostMediaKind(mimeType: medium.mimeType) == expected)
        #expect(medium.sensitive)
    }

    @Test func pollMapsFromJSONOnAPostAndOnABoostedQuestion() async throws {
        let poll = """
        {"__typename": "Poll", "id": "poll", "ends": "2026-07-13T10:30:00Z", "closed": false, "multiple": true,
         "viewerHasVoted": true, "voters": {"__typename": "PollVotersConnection", "totalCount": 4},
         "options": [
           {"__typename": "PollOption", "index": 0, "title": "Yes", "viewerHasVoted": true,
            "votes": {"__typename": "PollOptionVotesConnection", "totalCount": 3}},
           {"__typename": "PollOption", "index": 1, "title": "No", "viewerHasVoted": false,
            "votes": {"__typename": "PollOptionVotesConnection", "totalCount": 1}}]}
        """
        let expected = PollSnapshot(
            id: "poll",
            ends: "2026-07-13T10:30:00Z",
            closed: false,
            multiple: true,
            viewerHasVoted: true,
            options: [
                .init(index: 0, title: "Yes", votes: 3, viewerHasVoted: true),
                .init(index: 1, title: "No", votes: 1, viewerHasVoted: false)
            ],
            voters: 4
        )
        let question = PostJSON.post(id: "question", typename: "Question", poll: poll, sharedPost: nil)

        #expect(try await decode(PostJSON.post(id: "q", typename: "Question", poll: poll)).poll == expected)
        #expect(try await decode(PostJSON.post(id: "boost", sharedPost: question)).sharedPost?.poll == expected)
        #expect(try await decode(PostJSON.post(id: "note")).poll == nil)
    }

    @Test(arguments: [true, false])
    func viewerPermissionsComeFromTheServer(allowed: Bool) async throws {
        let post = try await decode(PostJSON.post(id: "post", canInteract: allowed))
        #expect([post.viewerCanShare, post.viewerCanQuote, post.viewerCanReply] == [allowed, allowed, allowed])
    }

    private func decode(_ json: String) async throws -> HackersPub.PostFields {
        try await HackersPub.PostFields(data: PostJSON.object(json))
    }
}
