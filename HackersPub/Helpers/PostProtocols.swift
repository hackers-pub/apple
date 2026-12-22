import Foundation

protocol EngagementStatsProtocol {
    var replies: Int { get }
    var reactions: Int { get }
    var shares: Int { get }
    var quotes: Int { get }
}

protocol ActorProtocol {
    var id: String { get }
    /// Display name as HTML; custom emoji are images.
    var name: String? { get }
    /// Display name as plain text; custom emoji are shortcodes.
    var rawName: String? { get }
    var handle: String { get }
    var avatarUrl: String { get }
}

protocol MediaProtocol {
    var url: String { get }
    var thumbnailUrl: String? { get }
    var alt: String? { get }
    var width: Int? { get }
    var height: Int? { get }
    var mimeType: String { get }
    var sensitive: Bool { get }
}

protocol QuotedPostProtocol {
    associatedtype ActorType: ActorProtocol
    associatedtype MediaType: MediaProtocol

    var id: String { get }
    var name: String? { get }
    var published: String { get }
    var content: String { get }
    var summary: String? { get }
    /// Plain text. For a sensitive post, the author's warning or an empty string.
    var excerpt: String { get }
    var url: String? { get }
    var sensitive: Bool { get }
    var visibility: PostVisibilityKind { get }
    var actor: ActorType { get }
    var media: [MediaType] { get }
}

protocol PostProtocol: QuotedPostProtocol {
    associatedtype SharedPostType: PostProtocol
    associatedtype QuotedPostType: QuotedPostProtocol
    associatedtype EngagementStatsType: EngagementStatsProtocol

    var iri: String { get }
    var sharedPost: SharedPostType? { get }
    var quotedPost: QuotedPostType? { get }
    var engagementStats: EngagementStatsType { get }
    var viewerHasShared: Bool { get }
    var viewerHasBookmarked: Bool { get }
    var viewerCanShare: Bool { get }
    var viewerCanQuote: Bool { get }
    var viewerCanReply: Bool { get }
    var poll: PollSnapshot? { get }

    var mentionedHandles: [String] { get }
    var isArticle: Bool { get }
}

extension PostProtocol {
    /// The post that a share, bookmark, reaction or vote applies to: the original of a boost.
    var interactionID: String {
        sharedPost?.id ?? id
    }

    var resolvedShareURL: URL? {
        if let url {
            let trimmedURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedURL.isEmpty,
               let resolvedURL = URL(string: trimmedURL),
               HTMLWebNavigationPolicy.isAllowedUserURL(resolvedURL) {
                return resolvedURL
            }
        }

        let trimmedIri = iri.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedIri.isEmpty,
              let resolvedIri = URL(string: trimmedIri),
              HTMLWebNavigationPolicy.isAllowedUserURL(resolvedIri)
        else {
            return nil
        }
        return resolvedIri
    }
}
