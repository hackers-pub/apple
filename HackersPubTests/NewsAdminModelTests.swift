import Apollo
import Foundation
@testable import HackersPub
import Testing

@MainActor
@Suite("News administration")
struct NewsAdminModelTests {
    private static let query = HackersPub.NewsAdminQuery.operationName
    private static let add = HackersPub.AddNewsExcludedPatternMutation.operationName

    private func state(moderator: Bool = true) -> StubNetworkTransport.Answer {
        .data("""
        {"viewer": {"__typename": "Account", "id": "viewer", "moderator": \(moderator)},
         "newsScoreStatus": null, "newsExcludedPatterns": [], "newsPenalizedStories": []}
        """)
    }

    @Test("L10N-3: a failed action keeps the input and shows no server text")
    func failedAction() async {
        let transport = StubNetworkTransport([
            Self.query: [state()],
            Self.add: [.errors([GraphQLError(["message": "duplicate key value"])])]
        ])
        var updates = 0
        let model = NewsAdminModel(client: transport.makeClient()) { updates += 1 }
        await model.loadIfNeeded()
        #expect(model.loadState.hasLoadedInitial)
        model.patternInput = "example.com/*"
        await model.addPattern()
        #expect(model.loadState.actionErrorMessage
            == UserFacingError(category: .unknown, context: .newsAdmin).localizedDescription)
        #expect(model.patternInput == "example.com/*")
        #expect(!model.isAddingPattern)
        #expect(updates == 0)
    }

    @Test("Text typed while a pattern is being added stays")
    func textTypedDuringAnAddition() async {
        let added = """
        {"addNewsExcludedPattern": {"__typename": "NewsExcludedPattern", "id": "1", "pattern": "first.example/*",
         "note": "Spam", "created": "2026-01-01T00:00:00Z"}}
        """
        let transport = StubNetworkTransport([Self.query: [state()], Self.add: [.data(added)]])
        let model = NewsAdminModel(client: transport.makeClient()) {}
        await model.loadIfNeeded()
        model.patternInput = "first.example/*"
        model.noteInput = "Spam"
        let addition = Task.immediate { await model.addPattern() }
        #expect(model.isAddingPattern)
        model.patternInput = "second.example/*"
        await addition.value

        #expect(model.loadState.actionErrorMessage == nil)
        #expect(model.patternInput == "second.example/*")
        #expect(model.noteInput.isEmpty)
    }

    @Test("Someone who is not a moderator sees why there is nothing")
    func notModerator() async {
        let model = NewsAdminModel(client: StubNetworkTransport([Self.query: [state(moderator: false)]]).makeClient()) {}
        await model.loadIfNeeded()
        #expect(model.loadState.showsInitialFailure)
    }
}
