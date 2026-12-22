import Foundation

/// Opens links that people tap in content, in the window they tapped in. Links to this server's pages
/// open on the current tab.
@MainActor
struct SceneLinkOpener: InAppLinkOpening {
    let authManager: any DeepLinkAuthenticating
    let navigationCoordinator: NavigationCoordinator
    let externalURLRouter: ExternalURLRouter
    var resolvePostID: (String) async throws -> String? = { try await DeepLinkPostResolver.resolvePostID(for: $0) }

    func open(_ url: URL) async -> InAppLinkResult {
        let isOwnedScheme = HackersPubURLRouter.isOwnedCustomScheme(url)
        guard isOwnedScheme || HTMLWebNavigationPolicy.isAllowedUserURL(url) else { return .rejected }

        guard let route = HackersPubURLRouter.resolve(url) else {
            return isOwnedScheme ? .rejected : openInBrowser(url)
        }
        // Whoever wrote the post could sign the reader in to an account of their own.
        if case .signInVerification = route { return .rejected }

        var result = InAppLinkResult.openedInApp
        let task = DeepLinkNavigator.open(
            route,
            source: .content,
            authManager: authManager,
            navigationCoordinator: navigationCoordinator,
            externalURLRouter: externalURLRouter,
            postDependencies: DeepLinkNavigator.PostDependencies(
                resolvePostID: resolvePostID,
                openFallback: { _ in result = openInBrowser(url) }
            )
        )
        await task?.value
        return result
    }

    private func openInBrowser(_ url: URL) -> InAppLinkResult {
        if HackersPubURLRouter.isHackersPubWebURL(url) {
            externalURLRouter.openInApp(url)
        } else {
            externalURLRouter.open(url)
        }
        return .openedInBrowser
    }
}
