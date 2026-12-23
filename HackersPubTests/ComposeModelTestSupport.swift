import ApolloAPI
import Foundation
@testable import HackersPub

/// Stands in for the server, the settings and the rest of the app behind one `ComposeModel`.
@MainActor
final class ComposeServicesStub {
    enum Failure: Error {
        case expected
    }

    var account: ComposeAccount? = ComposeAccount(
        id: "account-1",
        handle: "@me@example.com",
        defaultVisibility: .case(.public),
        defaultQuotePolicy: .case(.everyone)
    )
    /// What a later request for a missing account returns.
    var loadedAccount: ComposeAccount?
    var sessionToken: String? = "session-1"
    /// Known without a network, unlike the account.
    var recoveryAccountID: String? = "account-1"
    private let recoveryURL = URL.temporaryDirectory.appending(component: "compose-recovery-\(UUID().uuidString)")
    private lazy var recoveryDrafts = RecoveryDraftStore(rootURL: recoveryURL)
    var replyContextPage = ReplyContextPage(
        postID: "parent",
        visibility: .case(.followers),
        authorHandle: "@alice@example.com",
        mentionHandles: [],
        hasNextPage: false,
        endCursor: nil
    )
    var createNote: @MainActor () async throws -> CreateNoteDispatchOutcome = { .created(id: "note-1") }
    /// Runs before each upload answers.
    var beforeUploadAnswers: @MainActor () async throws -> Void = {}
    var generateAltText: @MainActor () async throws -> String = { "Generated description" }
    var rememberedLanguage: String?

    private(set) var mutations: [HackersPub.CreateNoteMutation] = []
    private(set) var uploads: [Data] = []
    private(set) var altTextContexts: [String] = []
    private(set) var events: [PostContentEvent] = []
    private(set) var timelineRefreshCount = 0

    /// The app ended: its files stay, but nobody owns them any more.
    func relaunch() {
        recoveryDrafts = RecoveryDraftStore(rootURL: recoveryURL)
    }

    var services: ComposeServices {
        ComposeServices(
            currentAccount: { self.account },
            recoveryAccountID: { self.recoveryAccountID },
            loadAccount: {
                self.account = self.account ?? self.loadedAccount
                return self.account
            },
            sessionBinding: { AuthRequestCredentialBinding(sessionToken: self.sessionToken) },
            recoveryDrafts: recoveryDrafts,
            fetchReplyContextPage: { _, _ in self.replyContextPage },
            fetchQuotedPost: { _ in nil },
            searchActors: { _ in [] },
            uploadImage: { data in
                self.uploads.append(data)
                let number = self.uploads.count
                try await self.beforeUploadAnswers()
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
                return try await self.generateAltText()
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
