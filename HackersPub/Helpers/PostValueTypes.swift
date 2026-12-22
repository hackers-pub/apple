import Foundation

/// Who can see a post.
enum PostVisibilityKind: Hashable, Sendable {
    case `public`
    case unlisted
    case followers
    case direct
    case none
    case unknown(String)
}

/// How an attachment must be presented, derived from its MIME type.
enum PostMediaKind: Hashable, Sendable {
    case image
    case video
    case unsupported(String)

    init(mimeType: String) {
        let type = mimeType.lowercased()
        if type.hasPrefix("image/") {
            self = .image
        } else if type.hasPrefix("video/") {
            self = .video
        } else {
            self = .unsupported(mimeType)
        }
    }
}

/// A poll as the server last reported it.
struct PollSnapshot: Equatable, Sendable {
    struct Option: Equatable, Sendable, Identifiable {
        let index: Int
        let title: String
        let votes: Int
        let viewerHasVoted: Bool

        var id: Int {
            index
        }
    }

    let id: String
    /// ISO 8601 end date.
    let ends: String
    let closed: Bool
    let multiple: Bool
    let viewerHasVoted: Bool
    let options: [Option]
    let voters: Int
}
