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
    private let currentSession: @MainActor () -> AuthSessionIdentity
    private var loaded: (handle: String, session: AuthSessionIdentity, actor: Actor)?

    init(
        coordinator: ActorRelationshipCoordinator = .shared,
        fetch: @escaping Fetch = HTMLRelationshipMenu.liveFetch,
        currentSession: @escaping @MainActor () -> AuthSessionIdentity = { AuthManager.shared.sessionIdentity }
    ) {
        self.coordinator = coordinator
        self.fetch = fetch
        self.currentSession = currentSession
    }

    /// Empty for the viewer's own account and while the relationship is unknown.
    func actions(handle: String) async -> [UIMenuElement] {
        guard let actor = await actor(handle: handle), !actor.isViewer else { return [] }

        let entry = coordinator.entry(for: actor.relationship)
        var actions: [UIMenuElement] = [action(for: entry.snapshot.primaryAction, on: entry)]
        if !entry.snapshot.viewerBlocks {
            actions.append(blockMenu(handle: handle, on: entry))
        }
        return actions
    }

    func perform(_ action: RelationshipAction, actorID: String) async {
        if case let .failure(error) = await coordinator.perform(action, actorID: actorID) {
            onError?(error)
        }
    }

    private func actor(handle: String) async -> Actor? {
        let session = currentSession()
        if let loaded, loaded.handle == handle, loaded.session == session,
           coordinator.snapshot(for: loaded.actor.relationship.actorID) != nil {
            return loaded.actor
        }
        let generation = coordinator.beginFetch()
        guard let actor = try? await fetch(handle) else { return nil }
        // Another account may have signed in meanwhile. The response is not about that account.
        guard currentSession() == session else { return nil }
        coordinator.seed(actor.relationship, generation: generation)
        // The coordinator refuses a response from before its last reset.
        guard coordinator.snapshot(for: actor.relationship.actorID) != nil else { return nil }
        loaded = (handle, session, actor)
        return actor
    }

    /// Asks before blocking: the menu names the person and says what a block does.
    private func blockMenu(handle: String, on entry: ActorRelationshipEntry) -> UIMenu {
        let confirm = action(for: .block, on: entry)
        confirm.title = String(
            format: NSLocalizedString("sneakpeek.block.confirm", comment: "Blocks at once; %@ is the handle"),
            handle
        )
        confirm.subtitle = NSLocalizedString("profile.block.confirm.message", comment: "What blocking does")
        return UIMenu(
            title: RelationshipAction.block.menuTitle,
            image: RelationshipAction.block.menuImage,
            options: .destructive,
            children: [confirm]
        )
    }

    private func action(for action: RelationshipAction, on entry: ActorRelationshipEntry) -> UIAction {
        var attributes: UIMenuElement.Attributes = entry.isPerformingAction ? .disabled : []
        if action == .block {
            attributes.insert(.destructive)
        }
        let actorID = entry.snapshot.actorID
        return UIAction(title: action.menuTitle, image: action.menuImage, attributes: attributes) { [self] _ in
            // Ties the action to the account that is signed in now.
            Task.immediate { await perform(action, actorID: actorID) }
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
