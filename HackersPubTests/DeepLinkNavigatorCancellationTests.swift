import Foundation
@testable import HackersPub
import Testing

private actor SuspendedPostByURLLookup {
    private var didStart = false
    private var startContinuation: CheckedContinuation<Void, Never>?
    private(set) var observedCancellationError = false

    func fetchPostID(for _: String) async throws -> String? {
        didStart = true
        startContinuation?.resume()
        startContinuation = nil

        do {
            try await Task.sleep(nanoseconds: 60_000_000_000)
            return nil
        } catch {
            observedCancellationError = error is CancellationError
            throw error
        }
    }

    func waitUntilStarted() async {
        guard !didStart else { return }
        await withCheckedContinuation { continuation in
            startContinuation = continuation
        }
    }
}

private enum LatePostResolutionError: Error {
    case failed
}

private actor LatePostResolutionController {
    private var didStart = false
    private var startContinuation: CheckedContinuation<Void, Never>?
    private var resultContinuation: CheckedContinuation<String?, Error>?

    func resolvePostID(for _: String) async throws -> String? {
        didStart = true
        startContinuation?.resume()
        startContinuation = nil

        return try await withCheckedThrowingContinuation { continuation in
            resultContinuation = continuation
        }
    }

    func waitUntilStarted() async {
        guard !didStart else { return }
        await withCheckedContinuation { continuation in
            startContinuation = continuation
        }
    }

    func complete(with postID: String?) {
        resultContinuation?.resume(returning: postID)
        resultContinuation = nil
    }

    func fail() {
        resultContinuation?.resume(throwing: LatePostResolutionError.failed)
        resultContinuation = nil
    }
}

@MainActor
private final class PostNavigationAuthenticationStub: DeepLinkAuthenticating {
    var isAuthenticated: Bool
    var sessionIdentity: AuthSessionIdentity

    init(isAuthenticated: Bool = false) {
        self.isAuthenticated = isAuthenticated
        sessionIdentity = AuthSessionIdentity(
            token: isAuthenticated ? "existing-session" : nil,
            generation: 0
        )
    }

    func completeLoginChallenge(
        token _: String,
        code _: String,
        expectedSession _: AuthSessionIdentity
    ) async throws {
        throw AuthError.verificationFailed
    }
}

struct DeepLinkNavigatorCancellationTests {
    @Test @MainActor func propagatesCancellationWithoutOpeningFallback() async throws {
        let url = try #require(URL(string: "https://hackers.pub/@alice/123"))
        let resolver = SuspendedPostByURLLookup()
        let coordinator = NavigationCoordinator()
        let router = ExternalURLRouter()
        var fallbackOpenCount = 0
        let dependencies = DeepLinkNavigator.PostDependencies(
            resolvePostID: { url in
                try await DeepLinkPostResolver.resolvePostID(
                    for: url,
                    fetchPostByURL: { url in
                        try await resolver.fetchPostID(for: url)
                    }
                )
            },
            openFallback: { _ in
                fallbackOpenCount += 1
            }
        )

        let task = try #require(
            DeepLinkNavigator.open(
                .postURL(url.absoluteString),
                source: .system,
                authManager: PostNavigationAuthenticationStub(),
                navigationCoordinator: coordinator,
                externalURLRouter: router,
                postDependencies: dependencies
            )
        )
        await resolver.waitUntilStarted()

        task.cancel()
        await task.value

        #expect(await resolver.observedCancellationError)
        #expect(fallbackOpenCount == 0)
        #expect(router.destination == nil)
        #expect(!coordinator.hasPath(for: .local))
    }

    @Test @MainActor func profileRouteCancelsInFlightPostResolutionAndIgnoresLateCompletion() async throws {
        try await expectNonPostRouteCancelsInFlightPost(
            completionResult: .success("late-post"),
            expectedPathAfterTrigger: [.profile(handle: "bob@hackers.pub")],
            expectedTab: .local
        ) { authManager, coordinator, router in
            DeepLinkNavigator.open(
                .profile(handle: "bob@hackers.pub"),
                source: .system,
                authManager: authManager,
                navigationCoordinator: coordinator,
                externalURLRouter: router
            )
        }
    }

    @Test @MainActor func newsStoryRouteCancelsInFlightPostResolutionAndIgnoresLateNilFallback() async throws {
        try await expectNonPostRouteCancelsInFlightPost(
            completionResult: .success(nil),
            expectedPathAfterTrigger: [.newsStory(id: "story-1")],
            expectedTab: .news
        ) { authManager, coordinator, router in
            DeepLinkNavigator.open(
                .newsStory(id: "story-1"),
                source: .system,
                authManager: authManager,
                navigationCoordinator: coordinator,
                externalURLRouter: router
            )
        }
    }

    @Test @MainActor func tagSearchRouteCancelsInFlightPostResolutionAndIgnoresLateErrorFallback() async throws {
        try await expectNonPostRouteCancelsInFlightPost(
            completionResult: .failure(LatePostResolutionError.failed),
            expectedPathAfterTrigger: [],
            expectedTab: .search
        ) { authManager, coordinator, router in
            let task = DeepLinkNavigator.open(
                .tagSearch("swift"),
                source: .system,
                authManager: authManager,
                navigationCoordinator: coordinator,
                externalURLRouter: router
            )
            #expect(coordinator.requestedSearch?.query == "swift")
            return task
        }
    }

    @Test @MainActor func signInVerificationGuestCancelsInFlightPostResolution() async throws {
        try await expectNonPostRouteCancelsInFlightPost(
            isAuthenticated: false,
            completionResult: .success("late-post"),
            expectedPathAfterTrigger: [],
            expectedTab: .signIn
        ) { authManager, coordinator, router in
            DeepLinkNavigator.open(
                .signInVerification(token: "magic-token", code: "magic-code"),
                source: .system,
                authManager: authManager,
                navigationCoordinator: coordinator,
                externalURLRouter: router
            )
        }
    }

    @Test @MainActor func signInVerificationAlreadySignedInCancelsInFlightPostResolution() async throws {
        try await expectNonPostRouteCancelsInFlightPost(
            isAuthenticated: true,
            completionResult: .success("late-post"),
            expectedPathAfterTrigger: [],
            expectedTab: .timeline
        ) { authManager, coordinator, router in
            let task = DeepLinkNavigator.open(
                .signInVerification(token: "stale-token", code: "stale-code"),
                source: .system,
                authManager: authManager,
                navigationCoordinator: coordinator,
                externalURLRouter: router
            )
            #expect(task == nil)
            #expect(coordinator.rootError == .signInVerificationAlreadySignedIn)
            return task
        }
    }

    @Test @MainActor func webFallbackURLCancelsInFlightPostResolution() async throws {
        let fallbackURL = try #require(URL(string: "https://example.com/unhandled"))
        var openedWebFallbackURLs: [URL] = []

        try await expectNonPostRouteCancelsInFlightPost(
            completionResult: .success("late-post"),
            expectedPathAfterTrigger: [],
            expectedTab: .local
        ) { authManager, coordinator, router in
            DeepLinkNavigator.open(
                fallbackURL,
                source: .system,
                authManager: authManager,
                navigationCoordinator: coordinator,
                externalURLRouter: router,
                urlDependencies: DeepLinkNavigator.URLDependencies { url in
                    openedWebFallbackURLs.append(url)
                }
            )
        }

        #expect(openedWebFallbackURLs == [fallbackURL])
    }

    @Test @MainActor func ignoredURLsDoNotCancelInFlightPostResolution() async throws {
        let resolver = LatePostResolutionController()
        let authentication = PostNavigationAuthenticationStub()
        let coordinator = NavigationCoordinator()
        let router = ExternalURLRouter()
        var postFallbackCount = 0
        var urlFallbackCount = 0
        let postDependencies = DeepLinkNavigator.PostDependencies(
            resolvePostID: { url in try await resolver.resolvePostID(for: url) },
            openFallback: { _ in postFallbackCount += 1 }
        )
        let urlDependencies = DeepLinkNavigator.URLDependencies { _ in
            urlFallbackCount += 1
        }

        let postTask = try #require(
            DeepLinkNavigator.open(
                .postURL("https://hackers.pub/@alice/123"),
                source: .system,
                authManager: authentication,
                navigationCoordinator: coordinator,
                externalURLRouter: router,
                postDependencies: postDependencies
            )
        )
        await resolver.waitUntilStarted()

        let ignoredURLs = try [
            #require(URL(string: "hackerspub://unknown")),
            #require(URL(string: "hackerspub://%40john@example%40evil.com")),
            #require(URL(string: "hackerspub://post?url=shortcuts://run")),
            #require(URL(string: "shortcuts://run")),
            #require(URL(string: "javascript:alert(1)")),
            // F14: http(s) URLs without a host are not web fallbacks.
            #require(URL(string: "https:relative")),
            #require(URL(string: "http:relative/path")),
            #require(URL(string: "https:///no-host"))
        ]

        for ignoredURL in ignoredURLs {
            let task = DeepLinkNavigator.open(
                ignoredURL,
                source: .system,
                authManager: authentication,
                navigationCoordinator: coordinator,
                externalURLRouter: router,
                urlDependencies: urlDependencies
            )
            #expect(task == nil)
            #expect(!postTask.isCancelled)
        }

        await resolver.complete(with: "resolved-post")
        await postTask.value

        #expect(urlFallbackCount == 0)
        #expect(postFallbackCount == 0)
        #expect(coordinator.paths[.local] == [.post(id: "resolved-post")])
    }

    @MainActor
    private func expectNonPostRouteCancelsInFlightPost(
        isAuthenticated: Bool = false,
        completionResult: Result<String?, Error>,
        expectedPathAfterTrigger: [NavigationDestination],
        expectedTab: AppTab,
        trigger: (PostNavigationAuthenticationStub, NavigationCoordinator, ExternalURLRouter) -> Task<Void, Never>?
    ) async throws {
        let resolver = LatePostResolutionController()
        let authentication = PostNavigationAuthenticationStub(isAuthenticated: isAuthenticated)
        let coordinator = NavigationCoordinator()
        let router = ExternalURLRouter()
        var postFallbackOpenCount = 0
        let dependencies = DeepLinkNavigator.PostDependencies(
            resolvePostID: { url in try await resolver.resolvePostID(for: url) },
            openFallback: { _ in postFallbackOpenCount += 1 }
        )

        let postTask = try #require(
            DeepLinkNavigator.open(
                .postURL("https://hackers.pub/@alice/123"),
                source: .system,
                authManager: authentication,
                navigationCoordinator: coordinator,
                externalURLRouter: router,
                postDependencies: dependencies
            )
        )
        await resolver.waitUntilStarted()

        let followUpTask = trigger(authentication, coordinator, router)
        #expect(postTask.isCancelled)

        switch completionResult {
        case let .success(postID):
            await resolver.complete(with: postID)
        case .failure:
            await resolver.fail()
        }
        await postTask.value
        await followUpTask?.value

        #expect(postFallbackOpenCount == 0)
        #expect(coordinator.currentTab == expectedTab)
        #expect((coordinator.paths[expectedTab] ?? []) == expectedPathAfterTrigger)
        let allDestinations = coordinator.paths.values.flatMap { $0 }
        #expect(!allDestinations.contains { destination in
            if case .post = destination { return true }
            return false
        })
    }
}
