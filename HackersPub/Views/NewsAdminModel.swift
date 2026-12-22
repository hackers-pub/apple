import Apollo
import Foundation
import Observation

/// What moderators see and change in the News administration sheet.
@MainActor
@Observable
final class NewsAdminModel {
    typealias AdminData = HackersPub.NewsAdminQuery.Data

    var patternInput = ""
    var noteInput = ""
    private(set) var status: AdminData.NewsScoreStatus?
    private(set) var excludedPatterns: [AdminData.NewsExcludedPattern] = []
    private(set) var penalizedStories: [AdminData.NewsPenalizedStory] = []
    private(set) var loadState = NewsAdminLoadState()
    private(set) var isAddingPattern = false
    private(set) var isRecomputing = false
    @ObservationIgnored private let client: ApolloClient
    @ObservationIgnored private let onDidUpdate: () -> Void

    init(client: ApolloClient = apolloClient, onDidUpdate: @escaping () -> Void) {
        self.client = client
        self.onDidUpdate = onDidUpdate
    }

    func loadIfNeeded() async {
        guard loadState.shouldLoadInitial else { return }
        await load()
    }

    func load() async {
        let requestID = loadState.begin()
        var outcome = NewsRequestOutcome.cancelled
        defer {
            loadState.finish(requestID: requestID, outcome: outcome)
        }

        do {
            let data = try await client.data(of: HackersPub.NewsAdminQuery(), cachePolicy: .networkOnly)
            guard loadState.isCurrent(requestID), !Task.isCancelled else { return }
            guard data.viewer?.moderator == true else {
                outcome = .failure(NSLocalizedString("news.admin.notAuthorized", comment: "News admin not authorized"))
                return
            }
            status = data.newsScoreStatus
            excludedPatterns = data.newsExcludedPatterns ?? []
            penalizedStories = data.newsPenalizedStories ?? []
            outcome = .success
        } catch where UserFacingErrorMapper.isCancellation(error) {
            // The sheet can be dismissed while the request is in flight.
        } catch {
            guard loadState.isCurrent(requestID), !Task.isCancelled else { return }
            outcome = .failure(Self.message(for: error))
        }
    }

    func recomputeScores() async {
        isRecomputing = true
        defer { isRecomputing = false }
        await change(
            refusal: NSLocalizedString("news.admin.recompute.failed", comment: "Recompute news scores failed")
        ) {
            try await client.payload(of: HackersPub.RecomputeNewsScoresMutation())
                .recomputeNewsScores.asRecomputeNewsScoresPayload != nil
        }
    }

    func addPattern() async {
        guard let pattern = patternInput.nilIfBlank else { return }
        let note = noteInput.nilIfBlank
        let sent = (pattern: patternInput, note: noteInput)
        isAddingPattern = true
        defer { isAddingPattern = false }
        await change(
            refusal: NSLocalizedString("news.admin.addPattern.failed", comment: "Add excluded pattern failed")
        ) {
            let mutation = HackersPub.AddNewsExcludedPatternMutation(
                pattern: pattern,
                note: note.map { .some($0) } ?? .none
            )
            let isAdded = try await client.payload(of: mutation).addNewsExcludedPattern.asNewsExcludedPattern != nil
            if isAdded {
                // The moderator may already be writing the next one.
                if patternInput == sent.pattern { patternInput = "" }
                if noteInput == sent.note { noteInput = "" }
            }
            return isAdded
        }
    }

    func removePattern(id: String) async {
        await change(
            refusal: NSLocalizedString("news.admin.removePattern.failed", comment: "Remove excluded pattern failed")
        ) {
            try await client.payload(of: HackersPub.RemoveNewsExcludedPatternMutation(id: id))
                .removeNewsExcludedPattern.asRemoveNewsExcludedPatternPayload != nil
        }
    }

    func clearPenalty(storyID: String) async {
        await change(
            refusal: NSLocalizedString("news.admin.clearPenalty.failed", comment: "Clear news penalty failed")
        ) {
            let mutation = HackersPub.SetNewsScorePenaltyMutation(id: storyID, penalty: .case(.none))
            return try await client.payload(of: mutation).setNewsScorePenalty?.asPostLink != nil
        }
    }

    func clearActionError() {
        loadState.clearActionError()
    }

    /// Sends a change and brings the sheet and the news list up to date.
    /// `send` returns whether the server accepted it.
    private func change(refusal: String, _ send: () async throws -> Bool) async {
        do {
            guard try await send() else {
                loadState.recordActionFailure(refusal)
                return
            }
            loadState.clearActionError()
            await load()
            onDidUpdate()
        } catch where UserFacingErrorMapper.isCancellation(error) {
            // Nobody is left to read about it.
        } catch {
            loadState.recordActionFailure(Self.message(for: error))
        }
    }

    private static func message(for error: any Error) -> String {
        UserFacingErrorMapper.map(error, context: .newsAdmin).localizedDescription
    }
}
