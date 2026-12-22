import Foundation
@testable import HackersPub

extension PostJSON {
    static func actor(_ id: String) -> String {
        """
        {"__typename": "Actor", "id": "\(id)", "name": "\(id)", "rawName": "\(id)",
         "handle": "@\(id)@example.com", "avatarUrl": "https://example.com/\(id).webp"}
        """
    }

    static func note(_ id: String, by author: String = "ada") -> String {
        withAuthor(author, post(id: id))
    }

    static func boost(_ id: String, by author: String, of original: (id: String, author: String)) -> String {
        withAuthor(author, post(id: id, sharedPost: "ORIGINAL"))
            .replacing("ORIGINAL", with: withAuthor(original.author, post(id: original.id, sharedPost: nil)))
    }

    private static func withAuthor(_ author: String, _ json: String) -> String {
        json.replacing(/"actor": \{[^}]*\}/, with: #""actor": \#(actor(author))"#)
    }

    static func connection(_ posts: [String], end: String? = nil) -> String {
        let edges = posts.map { #"{"__typename": "Edge", "cursor": "cursor", "node": \#($0)}"# }
        return """
        {"__typename": "Connection", "edges": [\(edges.joined(separator: ","))], "pageInfo":
          {"__typename": "PageInfo", "hasPreviousPage": false, "hasNextPage": \(end != nil),
           "startCursor": null, "endCursor": \(end.map { "\"\($0)\"" } ?? "null")}}
        """
    }
}

/// Stores of its own for a test, with a relationship service that never answers.
@MainActor
func makeVisibility() -> PostRowVisibility {
    PostRowVisibility(
        interactions: PostInteractionStore(),
        relationships: ActorRelationshipCoordinator(
            service: UnusedRelationshipService(),
            currentBinding: { AuthRequestCredentialBinding(sessionToken: "token") }
        )
    )
}

private struct UnusedRelationshipService: ActorRelationshipServicing {
    func perform(_: RelationshipAction, actorID _: String) async throws -> ActorRelationshipSnapshot {
        throw URLError(.unsupportedURL)
    }
}

@MainActor
extension PostRowVisibility {
    func block(_ actorID: String) {
        relationships.seed(
            ActorRelationshipSnapshot(actorID: actorID, followState: .none, followsViewer: false, viewerBlocks: true),
            generation: relationships.beginFetch()
        )
    }

    func delete(_ postID: String) {
        if let ticket = interactions.begin(.delete, on: postID) {
            interactions.commit(ticket, server: nil)
        }
    }
}
