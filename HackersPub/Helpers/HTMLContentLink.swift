import Foundation

/// Opens links that people tap in remote content.
@MainActor
struct HTMLContentLink {
    var inAppLinkOpener: (any InAppLinkOpening)?
    var authManager: AuthManager?
    var navigationCoordinator: NavigationCoordinator?
    var externalURLRouter: ExternalURLRouter?

    func open(_ url: URL) {
        guard Self.isOpenable(url) else { return }

        if let inAppLinkOpener {
            Task { _ = await inAppLinkOpener.open(url) }
            return
        }

        let router = externalURLRouter ?? .shared
        switch RendererLinkRoutingPolicy.action(for: url, hasNavigationCoordinator: navigationCoordinator != nil) {
        case .consumeOwnedScheme:
            return
        case .inAppBrowser:
            router.openInApp(url)
        case .external:
            router.open(url)
        case .deepLink:
            guard let navigationCoordinator else { return }
            DeepLinkNavigator.open(
                url,
                authManager: authManager ?? .shared,
                navigationCoordinator: navigationCoordinator,
                externalURLRouter: router
            )
        }
    }

    /// Content must never complete a sign-in: the challenge in such a link could
    /// belong to whoever wrote the post.
    nonisolated static func isOpenable(_ url: URL) -> Bool {
        guard HTMLWebNavigationPolicy.isAllowedUserURL(url) else { return false }
        if case .signInVerification = HackersPubURLRouter.resolve(url) { return false }
        return true
    }
}
