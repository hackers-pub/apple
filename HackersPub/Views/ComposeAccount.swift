import ApolloAPI
import Foundation

/// The signed-in account as the composer needs it: who writes, and how they like to publish.
struct ComposeAccount: Equatable {
    let id: String
    let handle: String
    let defaultVisibility: GraphQLEnum<HackersPub.PostVisibility>
    let defaultQuotePolicy: GraphQLEnum<HackersPub.QuotePolicy>
}

extension ComposeAccount {
    init(_ viewer: HackersPub.ViewerQuery.Data.Viewer) {
        self.init(
            id: viewer.id,
            handle: viewer.handle,
            defaultVisibility: viewer.defaultNoteVisibility,
            defaultQuotePolicy: viewer.defaultQuotePolicy
        )
    }
}
