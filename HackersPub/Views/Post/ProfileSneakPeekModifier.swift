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
    @Environment(SceneState.self) private var scene: SceneState?
    @State private var errorMessage: String?
    @State private var isShowingError = false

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
                    isPresented: $isShowingError,
                    presenting: errorMessage
                ) { _ in
                    Button(PostL10n.ok, role: .cancel) {}
                } message: { message in
                    Text(message)
                }
                .onChange(of: handle) {
                    isShowingError = false
                }
        } else {
            content
        }
    }

    private func show(_ message: String) {
        errorMessage = message
        isShowingError = true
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
            // Every menu asks again, so that it shows a request that was accepted meanwhile.
            let menu = HTMLRelationshipMenu()
            menu.onError = { show($0.localizedDescription) }
            actions.append(
                UIDeferredMenuElement { completion in
                    DeferredMenuMainActor.perform {
                        await completion(menu.actions(handle: handle))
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
            if let error = await ShareSheetPresentationCaller.shared.present(items: items, in: scene?.window) {
                show(error.userFacingMessage)
            }
        }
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
