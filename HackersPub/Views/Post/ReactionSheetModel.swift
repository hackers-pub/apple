import Foundation
import Observation

/// Loads who reacted and sends the viewer's reactions. Counts and the viewer's
/// own reactions live in the post's `PostInteractionEntry`.
@MainActor
@Observable
final class ReactionSheetModel {
    struct FailedReaction: Equatable {
        let emoji: String
        let message: String
    }

    typealias Fetch = @MainActor (_ postID: String) async throws -> PostReactionDetails

    /// The most used first.
    private(set) var reactions: [ReactionGroupInfo] = []
    private(set) var isLoading = false
    private(set) var loadError: UserFacingError?
    private(set) var failedReaction: FailedReaction?

    @ObservationIgnored private let fetch: Fetch
    @ObservationIgnored private var lastRequest = 0

    init(fetch: @escaping Fetch = PostReactionDetails.fetch) {
        self.fetch = fetch
    }

    /// The newest request wins.
    func load(postID: String, store: PostInteractionStore) async {
        lastRequest += 1
        let request = lastRequest
        isLoading = true
        loadError = nil
        let generation = store.beginFetch()
        do {
            let details = try await fetch(postID)
            store.seed(details.seed, generation: generation)
            guard request == lastRequest else { return }
            reactions = details.reactions.sorted {
                ($1.totalCount, $0.emoji) < ($0.totalCount, $1.emoji)
            }
            isLoading = false
        } catch {
            guard request == lastRequest else { return }
            isLoading = false
            if !UserFacingErrorMapper.isCancellation(error) {
                loadError = UserFacingErrorMapper.map(error, context: .engagementList)
            }
        }
    }

    func toggle(
        _ emoji: String,
        on entry: PostInteractionEntry,
        isAuthenticated: Bool,
        actions: PostActionCoordinator,
        store: PostInteractionStore
    ) async {
        failedReaction = nil
        guard isAuthenticated else {
            failedReaction = FailedReaction(emoji: emoji, message: ReactionL10n.signInRequired)
            return
        }

        let hasReacted = ReactionGroupIndex.viewerHasReacted(to: emoji, in: entry.reactionGroups ?? [])
        switch await actions.setReaction(.unicode(emoji), on: entry.postID, active: !hasReacted) {
        case .success:
            await load(postID: entry.postID, store: store)
        case let .failure(error):
            failedReaction = FailedReaction(emoji: emoji, message: error.localizedDescription)
        }
    }
}
