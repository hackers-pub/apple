import Foundation
import Observation

/// The viewer's choices in one poll, and the vote once it is sent.
///
/// A vote is final, so only the Vote button sends one. When its answer is lost, the
/// poll has to be looked up before the viewer can vote again.
@MainActor
@Observable
final class PollVoteModel {
    enum Failure: Equatable {
        /// The server may have counted the vote.
        case unconfirmed
        /// The server takes no more votes on this poll.
        case closed
        case refused(UserFacingError)

        var message: String {
            switch self {
            case .unconfirmed: PollL10n.unconfirmed
            case .closed: PollL10n.noLongerOpen
            case let .refused(error): error.localizedDescription
            }
        }

        /// Whether the poll on screen may be out of date.
        var needsRefresh: Bool {
            switch self {
            case .unconfirmed, .closed: true
            case .refused: false
            }
        }
    }

    typealias Fetch = @MainActor (_ questionID: String) async throws -> PostInteractionSeed

    private(set) var selection: Set<Int> = []
    private(set) var isVoting = false
    private(set) var isRefreshing = false
    private(set) var failure: Failure?
    private(set) var refreshError: UserFacingError?

    @ObservationIgnored private let fetch: Fetch

    init(fetch: @escaping Fetch = { try await PostReactionDetails.fetch(postID: $0).seed }) {
        self.fetch = fetch
    }

    /// Whether the choices can be changed.
    var acceptsChoices: Bool {
        !isVoting && failure?.needsRefresh != true
    }

    var canSubmit: Bool {
        acceptsChoices && !selection.isEmpty
    }

    func choose(_ index: Int, allowsMultiple: Bool) {
        guard acceptsChoices else { return }
        if !allowsMultiple {
            selection = [index]
        } else if selection.remove(index) == nil {
            selection.insert(index)
        }
    }

    /// Call it without a suspension after the tap, which ties the vote to the
    /// account that is signed in.
    func vote(questionID: String, actions: PostActionCoordinator) async {
        guard canSubmit else { return }
        isVoting = true
        failure = nil
        let result = await actions.vote(questionID: questionID, optionIndices: selection.sorted())
        isVoting = false
        switch result {
        case .success:
            selection = []
        case let .failure(error):
            failure = Failure(error)
        }
    }

    /// Asks the server for the poll as it is now. This never votes.
    func refresh(questionID: String, store: PostInteractionStore) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        refreshError = nil
        let generation = store.beginFetch()
        do {
            try await store.seed(fetch(questionID), generation: generation)
            failure = nil
        } catch {
            if !UserFacingErrorMapper.isCancellation(error) {
                refreshError = UserFacingErrorMapper.map(error, context: .postAction)
            }
        }
    }
}

private extension PollVoteModel.Failure {
    init(_ error: UserFacingError) {
        self = if error.isRetryable {
            // No answer arrived, or none that says what happened.
            .unconfirmed
        } else if case .invalidInput = error.category {
            .closed
        } else {
            .refused(error)
        }
    }
}
