import Apollo
import UIKit

/// The follow and block actions in a post's context menu.
@MainActor
final class HTMLRelationshipMenu {
    struct Actor {
        let isViewer: Bool
        let relationship: ActorRelationshipSnapshot
    }

    typealias Fetch = @MainActor (_ handle: String) async throws -> Actor?

    var onError: ((UserFacingError) -> Void)?

    private let coordinator: ActorRelationshipCoordinator
    private let fetch: Fetch
    private var loaded: (handle: String, actor: Actor)?

    init(coordinator: ActorRelationshipCoordinator = .shared, fetch: @escaping Fetch = HTMLRelationshipMenu.liveFetch) {
        self.coordinator = coordinator
        self.fetch = fetch
    }

    /// Empty for the viewer's own account and while the relationship is unknown.
    func actions(handle: String) async -> [UIAction] {
        guard let actor = await actor(handle: handle), !actor.isViewer else { return [] }

        let entry = coordinator.entry(for: actor.relationship)
        var actions = [action(for: entry.snapshot.primaryAction, on: entry)]
        if !entry.snapshot.viewerBlocks {
            actions.append(action(for: .block, on: entry))
        }
        return actions
    }

    func perform(_ action: RelationshipAction, actorID: String) async {
        if case let .failure(error) = await coordinator.perform(action, actorID: actorID) {
            onError?(error)
        }
    }

    private func actor(handle: String) async -> Actor? {
        if let loaded, loaded.handle == handle, coordinator.snapshot(for: loaded.actor.relationship.actorID) != nil {
            return loaded.actor
        }
        let generation = coordinator.beginFetch()
        guard let actor = try? await fetch(handle) else { return nil }
        coordinator.seed(actor.relationship, generation: generation)
        loaded = (handle, actor)
        return actor
    }

    private func action(for action: RelationshipAction, on entry: ActorRelationshipEntry) -> UIAction {
        var attributes: UIMenuElement.Attributes = entry.isPerformingAction ? .disabled : []
        if action == .block {
            attributes.insert(.destructive)
        }
        let actorID = entry.snapshot.actorID
        return UIAction(title: action.menuTitle, image: action.menuImage, attributes: attributes) { [self] _ in
            Task { await perform(action, actorID: actorID) }
        }
    }

    static func liveFetch(handle: String) async throws -> Actor? {
        let response = try await apolloClient.fetch(
            query: HackersPub.ActorRelationshipQuery(handle: handle),
            cachePolicy: .networkFirst
        )
        return response.data?.actorByHandle.map { actor in
            Actor(
                isViewer: actor.isViewer,
                relationship: ActorRelationshipSnapshot(actor.fragments.relationshipFields)
            )
        }
    }
}

private extension RelationshipAction {
    var menuTitle: String {
        switch self {
        case .follow:
            NSLocalizedString("sneakpeek.action.follow", comment: "Follow action")
        case .cancelRequest:
            NSLocalizedString("sneakpeek.action.cancelRequest", comment: "Cancel a pending follow request")
        case .unfollow, .removeFollower:
            NSLocalizedString("sneakpeek.action.unfollow", comment: "Unfollow action")
        case .block:
            NSLocalizedString("sneakpeek.action.block", comment: "Block action")
        case .unblock:
            NSLocalizedString("sneakpeek.action.unblock", comment: "Unblock action")
        }
    }

    var menuImage: UIImage? {
        switch self {
        case .follow: UIImage(systemName: "person.badge.plus")
        case .cancelRequest: UIImage(systemName: "person.badge.clock")
        case .unfollow, .removeFollower: UIImage(systemName: "person.badge.minus")
        case .block: UIImage(systemName: "hand.raised")
        case .unblock: UIImage(systemName: "nosign")
        }
    }
}
