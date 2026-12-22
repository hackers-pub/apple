import ApolloAPI
import Foundation
@testable import HackersPub

/// Stands in for the server, the settings and the rest of the app behind one `ComposeModel`.
@MainActor
final class ComposeServicesStub {
    enum Failure: Error {
        case expected
    }

    var replyContextPage = ReplyContextPage(
        postID: "parent",
        visibility: .case(.followers),
        authorHandle: "@alice@example.com",
        mentionHandles: [],
        hasNextPage: false,
        endCursor: nil
    )
    var createNote: @MainActor () async throws -> CreateNoteDispatchOutcome = { .created(id: "note-1") }
    var generatedAltText = "Generated description"
    var rememberedLanguage: String?

    private(set) var mutations: [HackersPub.CreateNoteMutation] = []
    private(set) var uploads: [Data] = []
    private(set) var altTextContexts: [String] = []
    private(set) var events: [PostContentEvent] = []
    private(set) var timelineRefreshCount = 0

    var services: ComposeServices {
        ComposeServices(
            fetchReplyContextPage: { _, _ in self.replyContextPage },
            fetchQuotedPost: { _ in nil },
            searchActors: { _ in [] },
            uploadImage: { data in
                self.uploads.append(data)
                let number = self.uploads.count
                return UploadedMedium(
                    id: "medium-\(number)",
                    nodeID: "node-\(number)",
                    url: "https://example.com/\(number)",
                    type: "image/webp",
                    width: nil,
                    height: nil
                )
            },
            generateAltText: { _, _, context in
                self.altTextContexts.append(context)
                return self.generatedAltText
            },
            noteDispatcher: ComposeNoteDispatcher { mutation in
                self.mutations.append(mutation)
                return try await self.createNote()
            },
            rememberedLanguage: { self.rememberedLanguage },
            rememberLanguage: { self.rememberedLanguage = $0 },
            publishEvent: { self.events.append($0) },
            refreshTimelines: { self.timelineRefreshCount += 1 }
        )
    }
}
