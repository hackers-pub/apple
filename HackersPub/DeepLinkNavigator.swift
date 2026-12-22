import Foundation

/// Where a link came from.
enum DeepLinkSource {
    /// The system handed it to the app, for example from Mail.
    case system
    /// It was tapped in the app, in text that anyone may have written. It opens on the current tab and
    /// can never sign in.
    case content
}

@MainActor
enum DeepLinkNavigator {
    @MainActor
    struct URLDependencies {
        let openFallback: (URL) -> Void

        static func live(externalURLRouter: ExternalURLRouter) -> Self {
            Self(openFallback: { url in
                DeepLinkNavigator.openFallbackURL(
                    url,
                    externalURLRouter: externalURLRouter
                )
            })
        }
    }

    @MainActor
    struct PostDependencies {
        let resolvePostID: (String) async throws -> String?
        let openFallback: (String) -> Void

        static func live(externalURLRouter: ExternalURLRouter) -> Self {
            Self(
                resolvePostID: { urlString in
                    try await DeepLinkPostResolver.resolvePostID(for: urlString)
                },
                openFallback: { urlString in
                    DeepLinkNavigator.openFallbackURL(
                        urlString,
                        externalURLRouter: externalURLRouter
                    )
                }
            )
        }
    }

    @MainActor
    struct ActivityPubDependencies {
        let resolveObject: (String, String?) async throws -> ActivityPubResolvedDestination?
        let waitForSessionReady: () async -> Void

        static func live(authManager: any DeepLinkAuthenticating) -> Self {
            Self(
                resolveObject: { pageURL, activityPubURL in
                    try await DeepLinkActivityPubResolver.resolve(
                        pageURL: pageURL,
                        activityPubURL: activityPubURL
                    )
                },
                waitForSessionReady: {
                    await DeepLinkNavigator.waitForSessionLoad(authManager: authManager)
                }
            )
        }
    }

    @discardableResult
    static func open(
        _ url: URL,
        source: DeepLinkSource = .content,
        authManager: any DeepLinkAuthenticating,
        navigationCoordinator: NavigationCoordinator,
        externalURLRouter: ExternalURLRouter,
        urlDependencies: URLDependencies? = nil,
        activityPubDependencies: ActivityPubDependencies? = nil
    ) -> Task<Void, Never>? {
        guard let route = HackersPubURLRouter.resolve(url) else {
            guard isWebFallbackURL(url) else { return nil }
            navigationCoordinator.cancelPostRoute()
            let dependencies = urlDependencies ?? .live(
                externalURLRouter: externalURLRouter
            )
            dependencies.openFallback(url)
            return nil
        }

        return open(
            route,
            source: source,
            authManager: authManager,
            navigationCoordinator: navigationCoordinator,
            externalURLRouter: externalURLRouter,
            activityPubDependencies: activityPubDependencies
        )
    }

    @discardableResult
    static func open(
        _ route: HackersPubDeepLinkRoute,
        source: DeepLinkSource = .content,
        authManager: any DeepLinkAuthenticating,
        navigationCoordinator: NavigationCoordinator,
        externalURLRouter: ExternalURLRouter,
        postDependencies: PostDependencies? = nil,
        activityPubDependencies: ActivityPubDependencies? = nil
    ) -> Task<Void, Never>? {
        switch route {
        case let .profile(handle):
            navigationCoordinator.cancelPostRoute()
            openProfile(
                handle,
                source: source,
                authManager: authManager,
                navigationCoordinator: navigationCoordinator
            )
            return nil
        case let .postURL(urlString):
            return openPost(
                urlString,
                source: source,
                authManager: authManager,
                navigationCoordinator: navigationCoordinator,
                externalURLRouter: externalURLRouter,
                dependencies: postDependencies
            )
        case let .activityPubObject(pageURL, activityPubURL):
            return openActivityPubObject(
                pageURL: pageURL,
                activityPubURL: activityPubURL,
                authManager: authManager,
                navigationCoordinator: navigationCoordinator,
                dependencies: activityPubDependencies
            )
        case let .newsStory(id):
            navigationCoordinator.cancelPostRoute()
            switch source {
            case .system:
                navigationCoordinator.navigateToNewsStory(id: id)
            case .content:
                pushOnCurrentTab(
                    .newsStory(id: id),
                    authManager: authManager,
                    navigationCoordinator: navigationCoordinator
                )
            }
            return nil
        case let .signInVerification(token, code):
            guard source == .system else { return nil }
            navigationCoordinator.cancelPostRoute()
            return openSignInVerification(
                token: token,
                code: code,
                authManager: authManager,
                navigationCoordinator: navigationCoordinator
            )
        case let .tagSearch(tag):
            navigationCoordinator.cancelPostRoute()
            navigationCoordinator.openSearch(query: tag)
            return nil
        }
    }

    private static func openProfile(
        _ handle: String,
        source: DeepLinkSource,
        authManager: any DeepLinkAuthenticating,
        navigationCoordinator: NavigationCoordinator
    ) {
        guard source == .system else {
            pushOnCurrentTab(
                .profile(handle: handle),
                authManager: authManager,
                navigationCoordinator: navigationCoordinator
            )
            return
        }
        navigationCoordinator.navigateToProfile(
            handle: handle,
            on: authManager.isAuthenticated ? .timeline : .local
        )
    }

    private static func pushOnCurrentTab(
        _ destination: NavigationDestination,
        authManager: any DeepLinkAuthenticating,
        navigationCoordinator: NavigationCoordinator
    ) {
        navigationCoordinator.setCurrentTab(
            AppTabSelectionPolicy.normalized(
                navigationCoordinator.currentTab,
                isAuthenticated: authManager.isAuthenticated
            )
        )
        navigationCoordinator.push(destination)
    }

    private static func openPost(
        _ urlString: String,
        source: DeepLinkSource,
        authManager: any DeepLinkAuthenticating,
        navigationCoordinator: NavigationCoordinator,
        externalURLRouter: ExternalURLRouter,
        dependencies: PostDependencies?
    ) -> Task<Void, Never> {
        let dependencies = dependencies ?? .live(externalURLRouter: externalURLRouter)
        let routeGeneration = navigationCoordinator.beginPostRoute()
        navigationCoordinator.setResolvingActivityPubRoute(true, for: routeGeneration)
        if source == .system {
            navigationCoordinator.setCurrentTab(
                AppTabSelectionPolicy.defaultTab(isAuthenticated: authManager.isAuthenticated),
                requested: true
            )
        }
        let tabAtStart = navigationCoordinator.currentTab

        let task = Task {
            await Task.yield()
            guard navigationCoordinator.ownsPostRoute(routeGeneration) else { return }
            defer { navigationCoordinator.finishPostRoute(routeGeneration) }

            do {
                if let postID = try await dependencies.resolvePostID(urlString) {
                    await MainActor.run {
                        guard
                            !Task.isCancelled,
                            navigationCoordinator.ownsPostRoute(routeGeneration)
                        else { return }
                        guard source == .system else {
                            // Someone who has moved on to another tab does not want the post there.
                            guard navigationCoordinator.currentTab == tabAtStart else { return }
                            pushOnCurrentTab(
                                .post(id: postID),
                                authManager: authManager,
                                navigationCoordinator: navigationCoordinator
                            )
                            return
                        }
                        let destination = AppTabSelectionPolicy.normalized(
                            navigationCoordinator.currentTab,
                            isAuthenticated: authManager.isAuthenticated
                        )
                        navigationCoordinator.navigateToPost(id: postID, on: destination)
                    }
                } else {
                    guard
                        !Task.isCancelled,
                        navigationCoordinator.ownsPostRoute(routeGeneration)
                    else { return }
                    dependencies.openFallback(urlString)
                }
            } catch is CancellationError {
                return
            } catch {
                print("Error resolving post URL: \(error)")
                guard
                    !Task.isCancelled,
                    navigationCoordinator.ownsPostRoute(routeGeneration)
                else { return }
                dependencies.openFallback(urlString)
            }
        }
        navigationCoordinator.retainPostRouteTask(task, for: routeGeneration)
        return task
    }

    private static func openActivityPubObject(
        pageURL: String,
        activityPubURL: String?,
        authManager: any DeepLinkAuthenticating,
        navigationCoordinator: NavigationCoordinator,
        dependencies: ActivityPubDependencies?
    ) -> Task<Void, Never> {
        let dependencies = dependencies ?? .live(authManager: authManager)
        let routeGeneration = navigationCoordinator.beginPostRoute()
        navigationCoordinator.setResolvingActivityPubRoute(true, for: routeGeneration)

        let task = Task {
            await Task.yield()
            guard !Task.isCancelled, navigationCoordinator.ownsPostRoute(routeGeneration) else { return }
            defer { navigationCoordinator.finishPostRoute(routeGeneration) }

            await dependencies.waitForSessionReady()
            guard !Task.isCancelled, navigationCoordinator.ownsPostRoute(routeGeneration) else { return }

            do {
                let resolved = try await dependencies.resolveObject(pageURL, activityPubURL)
                guard !Task.isCancelled, navigationCoordinator.ownsPostRoute(routeGeneration) else { return }

                switch resolved {
                case let .profile(handle):
                    let destination = AppTabSelectionPolicy.normalized(
                        navigationCoordinator.currentTab,
                        isAuthenticated: authManager.isAuthenticated
                    )
                    navigationCoordinator.navigateToProfile(handle: handle, on: destination)
                case let .post(postID):
                    let destination = AppTabSelectionPolicy.normalized(
                        navigationCoordinator.currentTab,
                        isAuthenticated: authManager.isAuthenticated
                    )
                    navigationCoordinator.navigateToPost(id: postID, on: destination)
                case nil:
                    if authManager.isAuthenticated {
                        navigationCoordinator.presentRootError(
                            .activityPubResolutionFailed(url: pageURL)
                        )
                    } else if authManager.isLoading {
                        navigationCoordinator.presentRootError(
                            .activityPubNetworkError(pageURL: pageURL, activityPubURL: activityPubURL)
                        )
                    } else {
                        navigationCoordinator.presentRootError(
                            .activityPubRequiresSignIn(url: pageURL)
                        )
                    }
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, navigationCoordinator.ownsPostRoute(routeGeneration) else { return }
                navigationCoordinator.presentRootError(
                    .activityPubNetworkError(pageURL: pageURL, activityPubURL: activityPubURL)
                )
            }
        }
        navigationCoordinator.retainPostRouteTask(task, for: routeGeneration)
        return task
    }

    static func waitForSessionLoad<C: Clock>(
        authManager: any DeepLinkAuthenticating,
        pollInterval: Duration = .milliseconds(50),
        maxWait: Duration = .seconds(5),
        clock: C = ContinuousClock()
    ) async where C.Duration == Duration {
        guard authManager.isLoading, !authManager.isAuthenticated else { return }
        let deadline = clock.now.advanced(by: maxWait)
        while authManager.isLoading && !authManager.isAuthenticated && !Task.isCancelled && clock.now < deadline {
            try? await clock.sleep(for: pollInterval)
        }
    }

    private static func openSignInVerification(
        token: String,
        code: String,
        authManager: any DeepLinkAuthenticating,
        navigationCoordinator: NavigationCoordinator
    ) -> Task<Void, Never>? {
        guard authManager.isLoading else {
            return offerSignIn(
                token: token,
                code: code,
                authManager: authManager,
                navigationCoordinator: navigationCoordinator
            )
        }
        // The link may have launched the app, before it knows whether someone is signed in.
        return Task {
            await waitForSessionLoad(authManager: authManager)
            await offerSignIn(
                token: token,
                code: code,
                authManager: authManager,
                navigationCoordinator: navigationCoordinator
            )?.value
        }
    }

    private static func offerSignIn(
        token: String,
        code: String,
        authManager: any DeepLinkAuthenticating,
        navigationCoordinator: NavigationCoordinator
    ) -> Task<Void, Never>? {
        selectSignInDestination(authManager: authManager, navigationCoordinator: navigationCoordinator)
        guard !authManager.isAuthenticated, authManager.sessionIdentity.token == nil else {
            navigationCoordinator.presentRootError(.signInVerificationAlreadySignedIn)
            return nil
        }
        guard authManager.isRequestedChallenge(token: token) else {
            navigationCoordinator.presentRootError(.signInVerificationUnrequested(token: token, code: code))
            return nil
        }
        return completeSignIn(
            token: token,
            code: code,
            authManager: authManager,
            navigationCoordinator: navigationCoordinator
        )
    }

    /// Call this directly only when the person has agreed to use the link.
    @discardableResult
    static func completeSignIn(
        token: String,
        code: String,
        authManager: any DeepLinkAuthenticating,
        navigationCoordinator: NavigationCoordinator
    ) -> Task<Void, Never> {
        let expectedSession = authManager.sessionIdentity
        return Task {
            do {
                try await authManager.completeLoginChallenge(
                    token: token,
                    code: code,
                    expectedSession: expectedSession
                )
                selectSignInDestination(authManager: authManager, navigationCoordinator: navigationCoordinator)
            } catch AuthError.sessionChanged {
                navigationCoordinator.presentRootError(.signInVerificationSessionChanged)
            } catch {
                navigationCoordinator.presentRootError(.signInVerificationFailed)
            }
        }
    }

    private static func selectSignInDestination(
        authManager: any DeepLinkAuthenticating,
        navigationCoordinator: NavigationCoordinator
    ) {
        let destination = AppTabSelectionPolicy.signInVerificationDestination(
            isAuthenticated: authManager.isAuthenticated,
            currentTab: navigationCoordinator.currentTab
        )
        navigationCoordinator.setCurrentTab(destination, requested: true)
    }

    private static func openFallbackURL(
        _ urlString: String,
        externalURLRouter: ExternalURLRouter
    ) {
        guard let url = URL(string: urlString) else { return }
        openFallbackURL(url, externalURLRouter: externalURLRouter)
    }

    private static func openFallbackURL(
        _ url: URL,
        externalURLRouter: ExternalURLRouter
    ) {
        guard isWebFallbackURL(url) else { return }

        if HackersPubURLRouter.isHackersPubWebURL(url) {
            externalURLRouter.openInApp(url)
        } else {
            externalURLRouter.open(url)
        }
    }

    private static func isWebFallbackURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        guard ["http", "https"].contains(scheme) else { return false }
        // A web fallback must name a real origin. Host-less forms such as
        // `https:relative` are not openable web pages and must neither cancel
        // an in-flight post route nor reach the external URL router.
        guard let host = url.host(percentEncoded: false), !host.isEmpty else {
            return false
        }
        return true
    }
}
