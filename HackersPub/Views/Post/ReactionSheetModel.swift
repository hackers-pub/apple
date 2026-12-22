import Foundation
import Observation

/// Loads who reacted and sends the viewer's reactions. Counts and the viewer's
/// own reactions live in the post's `PostInteractionEntry`.
@MainActor
@Observable
final class ReactionSheetModel {
    struct FailedReaction: Equatable {
        let reaction: ReactionIdentity
        let message: String
    }

    typealias Fetch = @MainActor (_ postID: String) async throws -> PostReactionDetails
    typealias FetchReactors = @MainActor (
        _ postID: String,
        _ reaction: ReactionIdentity,
        _ cursor: String
    ) async throws -> ReactorsPage

    /// The most used first.
    private(set) var reactions: [ReactionGroupInfo] = []
    private(set) var isLoading = false
    private(set) var loadError: UserFacingError?
    private(set) var failedReaction: FailedReaction?
    /// Groups, by ID, whose next page is loading or failed to load.
    private(set) var loadingGroupIDs: Set<String> = []
    private(set) var pageErrors: [String: UserFacingError] = [:]

    @ObservationIgnored private let fetch: Fetch
    @ObservationIgnored private let fetchReactors: FetchReactors
    @ObservationIgnored private var lastRequest = 0

    init(
        fetch: @escaping Fetch = PostReactionDetails.fetch,
        fetchReactors: @escaping FetchReactors = PostReactionDetails.fetchReactors
    ) {
        self.fetch = fetch
        self.fetchReactors = fetchReactors
    }

    /// The newest request wins.
    func load(postID: String, store: PostInteractionStore) async {
        lastRequest += 1
        let request = lastRequest
        isLoading = true
        loadError = nil
        // The pages of the earlier list are dropped with it.
        loadingGroupIDs = []
        pageErrors = [:]
        let generation = store.beginFetch()
        do {
            let details = try await fetch(postID)
            store.seed(details.seed, generation: generation)
            guard request == lastRequest else { return }
            reactions = details.reactions.sorted {
                ($1.totalCount, $0.reaction.name) < ($0.totalCount, $1.reaction.name)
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

    func loadMoreReactors(of groupID: String, postID: String) async {
        guard !isLoading, !loadingGroupIDs.contains(groupID),
              let group = reactions.first(where: { $0.id == groupID }), let cursor = group.nextCursor
        else {
            return
        }
        let request = lastRequest
        loadingGroupIDs.insert(groupID)
        pageErrors[groupID] = nil
        do {
            let page = try await fetchReactors(postID, group.reaction, cursor)
            guard request == lastRequest else { return }
            loadingGroupIDs.remove(groupID)
            guard let index = reactions.firstIndex(where: { $0.id == groupID }) else { return }
            let knownIDs = Set(reactions[index].reactors.map(\.id))
            reactions[index].reactors += page.reactors.filter { !knownIDs.contains($0.id) }
            // The same cursor again would never end.
            reactions[index].nextCursor = page.nextCursor == cursor ? nil : page.nextCursor
        } catch {
            guard request == lastRequest else { return }
            loadingGroupIDs.remove(groupID)
            if !UserFacingErrorMapper.isCancellation(error) {
                pageErrors[groupID] = UserFacingErrorMapper.map(error, context: .engagementList)
            }
        }
    }

    func toggle(
        _ reaction: ReactionIdentity,
        on entry: PostInteractionEntry,
        isAuthenticated: Bool,
        actions: PostActionCoordinator,
        store: PostInteractionStore
    ) async {
        failedReaction = nil
        guard isAuthenticated else {
            failedReaction = FailedReaction(reaction: reaction, message: ReactionL10n.signInRequired)
            return
        }

        let hasReacted = ReactionGroupIndex.viewerHasReacted(with: reaction, in: entry.reactionGroups ?? [])
        switch await actions.setReaction(reaction, on: entry.postID, active: !hasReacted) {
        case .success:
            await load(postID: entry.postID, store: store)
        case let .failure(error):
            failedReaction = FailedReaction(reaction: reaction, message: error.localizedDescription)
        }
    }
}
