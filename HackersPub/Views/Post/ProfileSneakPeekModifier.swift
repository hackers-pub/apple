import Apollo
import SwiftUI
import UIKit

@MainActor
private func withPreviewEnvironment<V: View>(
    _ view: V,
    authManager: AuthManager,
    navigationCoordinator: NavigationCoordinator,
    externalURLRouter: ExternalURLRouter
) -> some View {
    view
        .environment(authManager)
        .environment(navigationCoordinator)
        .environment(externalURLRouter)
        .environmentObject(FontSettingsManager.shared)
}

private struct ProfileSneakPeekModifier: ViewModifier {
    let handle: String?
    @Environment(AuthManager.self) private var authManager
    @Environment(NavigationCoordinator.self) private var navigationCoordinator
    @Environment(ExternalURLRouter.self) private var externalURLRouter
    @State private var relationship: ActorRelationshipState?
    @State private var relationshipActionErrorMessage: String?
    @State private var isApplyingRelationshipAction = false
    @State private var relationshipStateUpdateGate = ActorRelationshipStateUpdateGate()

    func body(content: Content) -> some View {
        if let handle {
            content
                .uiContextMenu(
                    makeConfiguration: { windowSize in
                        makeProfileContextMenuConfiguration(handle: handle, windowSize: windowSize)
                    },
                    onCommit: {
                        navigationCoordinator.navigateToProfile(handle: handle)
                    }
                )
                .alert(
                    NSLocalizedString("actorRelation.error.title", comment: "Actor relation action error title"),
                    isPresented: Binding(
                        get: { relationshipActionErrorMessage != nil },
                        set: { isPresented in
                            if !isPresented {
                                relationshipActionErrorMessage = nil
                            }
                        }
                    )
                ) {
                    Button(NSLocalizedString("compose.error.ok", comment: "OK button"), role: .cancel) {
                        relationshipActionErrorMessage = nil
                    }
                } message: {
                    Text(relationshipActionErrorMessage ?? "")
                }
                .onChange(of: handle) {
                    relationshipStateUpdateGate.invalidate()
                    relationship = nil
                    relationshipActionErrorMessage = nil
                }
        } else {
            content
        }
    }

    @MainActor
    private func loadRelationship(cachePolicy: CachePolicy.Query.SingleResponse = .networkFirst) async {
        guard let handle else {
            relationshipStateUpdateGate.invalidate()
            relationship = nil
            return
        }
        let request = relationshipStateUpdateGate.begin(handle: handle)

        do {
            let fetchedRelationship = try await ActorRelationshipService.fetch(
                handle: handle,
                cachePolicy: cachePolicy
            )
            guard canApplyRelationshipStateUpdate(request) else { return }
            relationship = fetchedRelationship
        } catch {
            guard canApplyRelationshipStateUpdate(request) else { return }
        }
    }

    private func canApplyRelationshipStateUpdate(_ request: ActorRelationshipRequestToken) -> Bool {
        relationshipStateUpdateGate.allows(request, currentHandle: handle)
    }

    private func performRelationshipAction(_ action: ActorRelationshipAction, handle: String) {
        guard authManager.isAuthenticated else { return }
        guard !isApplyingRelationshipAction else { return }

        let request = relationshipStateUpdateGate.begin(handle: handle)
        isApplyingRelationshipAction = true
        Task {
            defer { isApplyingRelationshipAction = false }

            do {
                let currentRelationship: ActorRelationshipState
                if let relationship, relationship.handle == handle {
                    currentRelationship = relationship
                } else if let fetched = try await ActorRelationshipService.fetch(
                    handle: handle,
                    cachePolicy: .networkOnly
                ) {
                    guard canApplyRelationshipStateUpdate(request) else { return }
                    currentRelationship = fetched
                    self.relationship = fetched
                } else {
                    throw ActorRelationshipServiceError.actorNotFound
                }

                guard !currentRelationship.isViewer else { return }

                try await ActorRelationshipService.perform(action: action, actorId: currentRelationship.actorId)
                let refreshedRelationship = try await ActorRelationshipService.fetch(
                    handle: handle,
                    cachePolicy: .networkOnly
                )
                guard canApplyRelationshipStateUpdate(request) else { return }
                relationship = refreshedRelationship
            } catch {
                guard canApplyRelationshipStateUpdate(request) else { return }
                relationshipActionErrorMessage = error.localizedDescription
            }
        }
    }

    private func makeProfileContextMenuConfiguration(handle: String, windowSize: CGSize?) -> UIContextMenuConfiguration {
        UIContextMenuConfiguration(
            identifier: nil,
            previewProvider: {
                let preview = withPreviewEnvironment(
                    ActorProfileViewWrapper(handle: handle)
                        .frame(
                            width: SneakPeekPreviewLayout.width(inContainerOfWidth: windowSize?.width),
                            height: SneakPeekPreviewLayout.height
                        )
                        .ignoresSafeArea(),
                    authManager: authManager,
                    navigationCoordinator: navigationCoordinator,
                    externalURLRouter: externalURLRouter
                )
                let controller = UIHostingController(rootView: preview)
                controller.view.backgroundColor = .systemBackground
                controller.view.insetsLayoutMarginsFromSafeArea = false
                controller.view.directionalLayoutMargins = .zero
                return controller
            },
            actionProvider: { _ in
                UIMenu(children: makeProfileContextActions(handle: handle))
            }
        )
    }

    private func makeProfileContextActions(handle: String) -> [UIMenuElement] {
        var actions: [UIMenuElement] = []

        if authManager.isAuthenticated {
            actions.append(
                UIDeferredMenuElement { completion in
                    DeferredMenuMainActor.perform {
                        await loadRelationship()
                        let elements = profileRelationshipActions(handle: handle)
                        completion(elements)
                    }
                }
            )
        }

        if let profileURL = actorProfileURL(handle: handle) {
            let shareProfileAction = UIAction(
                title: NSLocalizedString("sneakpeek.action.shareProfileLink", comment: "Share profile link"),
                image: UIImage(systemName: "link")
            ) { _ in
                presentShareSheet(items: [profileURL])
            }
            actions.append(shareProfileAction)
        }

        return actions
    }

    private func presentShareSheet(items: [Any]) {
        Task { @MainActor in
            if let error = await ShareSheetPresentationCaller.shared.present(items: items) {
                relationshipActionErrorMessage = error.userFacingMessage
            }
        }
    }

    @MainActor
    private func profileRelationshipActions(handle: String) -> [UIMenuElement] {
        guard authManager.isAuthenticated,
              let relationship,
              !relationship.isViewer
        else {
            return []
        }

        var followAttributes: UIMenuElement.Attributes = []
        if isApplyingRelationshipAction {
            followAttributes.insert(.disabled)
        }

        let followAction = UIAction(
            title: relationship.viewerFollows
                ? NSLocalizedString("sneakpeek.action.unfollow", comment: "Unfollow action")
                : NSLocalizedString("sneakpeek.action.follow", comment: "Follow action"),
            image: UIImage(systemName: relationship.viewerFollows ? "person.badge.minus" : "person.badge.plus"),
            attributes: followAttributes
        ) { _ in
            performRelationshipAction(
                relationship.viewerFollows ? .unfollow : .follow,
                handle: handle
            )
        }

        var blockAttributes: UIMenuElement.Attributes = []
        if isApplyingRelationshipAction {
            blockAttributes.insert(.disabled)
        }
        if !relationship.viewerBlocks {
            blockAttributes.insert(.destructive)
        }

        let blockAction = UIAction(
            title: relationship.viewerBlocks
                ? NSLocalizedString("sneakpeek.action.unblock", comment: "Unblock action")
                : NSLocalizedString("sneakpeek.action.block", comment: "Block action"),
            image: UIImage(systemName: relationship.viewerBlocks ? "nosign" : "hand.raised"),
            attributes: blockAttributes
        ) { _ in
            performRelationshipAction(
                relationship.viewerBlocks ? .unblock : .block,
                handle: handle
            )
        }

        return [followAction, blockAction]
    }
}

extension View {
    func profileSneakPeek(handle: String?) -> some View {
        modifier(ProfileSneakPeekModifier(handle: handle))
    }
}

enum DeferredMenuMainActor {
    static func perform(_ operation: @escaping @MainActor () async -> Void) {
        Task { @MainActor in
            await operation()
        }
    }
}
