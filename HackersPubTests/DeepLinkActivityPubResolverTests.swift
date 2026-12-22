import Foundation
@testable import HackersPub
import Synchronization
import Testing

private actor ActivityPubLookupRecorder {
    private(set) var queries: [String] = []
    private let responder: @Sendable (String) async throws -> String?

    init(responder: @escaping @Sendable (String) async throws -> String?) {
        self.responder = responder
    }

    func search(_ query: String) async throws -> String? {
        queries.append(query)
        return try await responder(query)
    }
}

/// Sleeping advances the time at once, so waiting takes no real time.
private final class ManualClock: Clock {
    struct Instant: InstantProtocol {
        var offset: Duration

        func advanced(by duration: Duration) -> Self { Self(offset: offset + duration) }
        func duration(to other: Self) -> Duration { other.offset - offset }
        static func < (lhs: Self, rhs: Self) -> Bool { lhs.offset < rhs.offset }
    }

    private let time = Mutex(Duration.zero)
    private let onSleep: @MainActor @Sendable (Duration) -> Void

    init(onSleep: @escaping @MainActor @Sendable (Duration) -> Void = { _ in }) {
        self.onSleep = onSleep
    }

    var now: Instant { Instant(offset: time.withLock { $0 }) }
    var minimumResolution: Duration { .zero }

    func sleep(until deadline: Instant, tolerance _: Duration?) async throws {
        time.withLock { $0 = max($0, deadline.offset) }
        await onSleep(deadline.offset)
    }
}

private enum ActivityPubStubError: Error {
    case networkUnavailable
}

@MainActor
private final class ColdStartAuthStub: DeepLinkAuthenticating {
    var isAuthenticated: Bool
    var isLoading: Bool
    var sessionIdentity: AuthSessionIdentity

    init(isAuthenticated: Bool, isLoading: Bool = false) {
        self.isAuthenticated = isAuthenticated
        self.isLoading = isLoading
        sessionIdentity = AuthSessionIdentity(
            token: isAuthenticated ? "session-token" : nil,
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

struct DeepLinkActivityPubResolverTests {
    @Test func routerAcceptsValidActivityPubCustomSchemeURLs() throws {
        let url = try #require(
            URL(
                string: "hackerspub://activitypub?url=https%3A%2F%2Fmastodon.social%2F%40gargron&ap_url=https%3A%2F%2Fmastodon.social%2Fusers%2Fgargron"
            )
        )

        #expect(
            HackersPubURLRouter.resolve(url) == .activityPubObject(
                pageURL: "https://mastodon.social/@gargron",
                activityPubURL: "https://mastodon.social/users/gargron"
            )
        )
    }

    @Test func routerDeduplicatesIdenticalActivityPubURL() throws {
        let url = try #require(
            URL(
                string: "hackerspub://activitypub?url=https%3A%2F%2Fexample.org%2Fpost%2F1&ap_url=https%3A%2F%2Fexample.org%2Fpost%2F1"
            )
        )

        #expect(
            HackersPubURLRouter.resolve(url) == .activityPubObject(
                pageURL: "https://example.org/post/1",
                activityPubURL: nil
            )
        )
    }

    @Test func routerShortCircuitsNativeHackersPubRoutes() throws {
        let profileURL = try #require(
            URL(
                string: "hackerspub://activitypub?url=https%3A%2F%2Fhackers.pub%2F%40dahlia&ap_url=https%3A%2F%2Fhackers.pub%2Fap%2Factors%2Fdahlia"
            )
        )
        #expect(HackersPubURLRouter.resolve(profileURL) == .profile(handle: "dahlia@hackers.pub"))

        let noteUUID = "0194b1e0-1234-7000-8000-000000000001"
        let noteURL = try #require(
            URL(
                string: "hackerspub://activitypub?url=https%3A%2F%2Fhackers.pub%2F%40dahlia%2F\(noteUUID)"
            )
        )
        #expect(HackersPubURLRouter.resolve(noteURL) == .postURL("https://hackers.pub/@dahlia/\(noteUUID)"))
    }

    @Test func routerRejectsInvalidActivityPubSchemePayloads() throws {
        let invalidURLs = [
            "hackerspub://activitypub",
            "hackerspub://activitypub?url=javascript:alert(1)",
            "hackerspub://activitypub?url=shortcuts://run",
            "hackerspub://activitypub?url=https:///missing-host",
            "hackerspub://activitypub?url=https://mastodon.social/@gargron&ap_url=file:///etc/passwd",
            "hackerspub://activitypub?url=https://mastodon.social/@gargron&ap_url=javascript:void(0)"
        ]

        for rawURL in invalidURLs {
            let url = try #require(URL(string: rawURL))
            #expect(
                HackersPubURLRouter.resolve(url) == nil,
                "Expected malformed activitypub deep link to be rejected: \(rawURL)"
            )
        }
    }

    @Test func resolverPrefersActivityPubURLAndFallsBackToPageURL() async throws {
        let recorder = ActivityPubLookupRecorder { query in
            if query == "https://mastodon.social/users/gargron" {
                return nil
            }
            return "/@gargron@mastodon.social"
        }

        let destination = try await DeepLinkActivityPubResolver.resolve(
            pageURL: "https://mastodon.social/@gargron",
            activityPubURL: "https://mastodon.social/users/gargron",
            dependencies: DeepLinkActivityPubResolver.Dependencies(
                searchObjectURL: { query in try await recorder.search(query) },
                resolvePostByHandleAndUUID: { _, _ in nil },
                resolveArticleByYearAndSlug: { _, _, _ in nil },
                resolvePostByURL: { _ in nil }
            )
        )

        #expect(destination == .profile(handle: "gargron@mastodon.social"))
        #expect(await recorder.queries == [
            "https://mastodon.social/users/gargron",
            "https://mastodon.social/@gargron"
        ])
    }

    @Test func resolverResolvesRemotePostUUIDViaActorPostByUuidQuery() async throws {
        let uuid = "0194b1e0-1234-7000-8000-000000000042"
        let destination = try await DeepLinkActivityPubResolver.resolve(
            pageURL: "https://ghost.example/hello-fediverse/",
            activityPubURL: "https://ghost.example/ap/articles/hello-fediverse",
            dependencies: DeepLinkActivityPubResolver.Dependencies(
                searchObjectURL: { _ in "/@author@ghost.example/\(uuid)" },
                resolvePostByHandleAndUUID: { handle, resolvedUUID in
                    #expect(handle == "author@ghost.example")
                    #expect(resolvedUUID == uuid)
                    return "Article:relay-id-42"
                },
                resolveArticleByYearAndSlug: { _, _, _ in nil },
                resolvePostByURL: { _ in nil }
            )
        )

        #expect(destination == .post(id: "Article:relay-id-42"))
    }

    @Test func resolverResolvesLocalArticleByYearAndSlug() async throws {
        let destination = try await DeepLinkActivityPubResolver.resolve(
            pageURL: "https://hackers.pub/ap/articles/123",
            activityPubURL: nil,
            dependencies: DeepLinkActivityPubResolver.Dependencies(
                searchObjectURL: { _ in "https://hackers.pub/@dahlia/2026/safari-extension" },
                resolvePostByHandleAndUUID: { _, _ in nil },
                resolveArticleByYearAndSlug: { handle, year, slug in
                    #expect(handle == "dahlia")
                    #expect(year == "2026")
                    #expect(slug == "safari-extension")
                    return "Article:local-123"
                },
                resolvePostByURL: { _ in nil }
            )
        )

        #expect(destination == .post(id: "Article:local-123"))
    }

    @Test func resolverRejectsOffOriginSearchObjectRedirects() async throws {
        let destination = try await DeepLinkActivityPubResolver.resolve(
            pageURL: "https://mastodon.social/@gargron",
            activityPubURL: nil,
            dependencies: DeepLinkActivityPubResolver.Dependencies(
                searchObjectURL: { _ in "https://evil.example/@gargron" },
                resolvePostByHandleAndUUID: { _, _ in nil },
                resolveArticleByYearAndSlug: { _, _, _ in nil },
                resolvePostByURL: { _ in nil }
            )
        )

        #expect(destination == nil)
    }

    @Test @MainActor func navigatorWaitsForColdStartSessionBeforeResolving() async throws {
        let auth = ColdStartAuthStub(isAuthenticated: false, isLoading: true)
        let coordinator = NavigationCoordinator()
        var openedExternally: [URL] = []
        let router = ExternalURLRouter(systemOpener: { openedExternally.append($0) })
        var wasAuthenticatedWhenResolved = false
        // The session arrives while the navigator waits for it.
        let clock = ManualClock { elapsed in
            guard elapsed >= .milliseconds(20) else { return }
            #expect(coordinator.isResolvingActivityPubRoute)
            auth.isAuthenticated = true
            auth.isLoading = false
        }

        let dependencies = DeepLinkNavigator.ActivityPubDependencies(
            resolveObject: { _, _ in
                wasAuthenticatedWhenResolved = auth.isAuthenticated
                return .profile(handle: "gargron@mastodon.social")
            },
            waitForSessionReady: {
                await DeepLinkNavigator.waitForSessionLoad(
                    authManager: auth,
                    pollInterval: .milliseconds(5),
                    maxWait: .seconds(1),
                    clock: clock
                )
            }
        )

        let task = try #require(
            DeepLinkNavigator.open(
                .activityPubObject(
                    pageURL: "https://mastodon.social/@gargron",
                    activityPubURL: "https://mastodon.social/users/gargron"
                ),
                authManager: auth,
                navigationCoordinator: coordinator,
                externalURLRouter: router,
                activityPubDependencies: dependencies
            )
        )

        #expect(coordinator.isResolvingActivityPubRoute)

        await task.value

        #expect(wasAuthenticatedWhenResolved)
        #expect(!coordinator.isResolvingActivityPubRoute)
        #expect(coordinator.currentTab == .timeline)
        #expect(coordinator.paths[.timeline] == [.profile(handle: "gargron@mastodon.social")])
        #expect(openedExternally.isEmpty)
        #expect(router.destination == nil)
    }

    @Test @MainActor func navigatorShowsSignInNoticeForGuestUnresolvedObjectWithoutLoopingToSafari() async throws {
        let auth = ColdStartAuthStub(isAuthenticated: false)
        let coordinator = NavigationCoordinator()
        var openedExternally: [URL] = []
        let router = ExternalURLRouter(systemOpener: { openedExternally.append($0) })
        let pageURL = "https://mastodon.social/@gargron"

        let task = try #require(
            DeepLinkNavigator.open(
                .activityPubObject(pageURL: pageURL, activityPubURL: nil),
                authManager: auth,
                navigationCoordinator: coordinator,
                externalURLRouter: router,
                activityPubDependencies: DeepLinkNavigator.ActivityPubDependencies(
                    resolveObject: { _, _ in nil },
                    waitForSessionReady: {}
                )
            )
        )

        await task.value

        #expect(!coordinator.isResolvingActivityPubRoute)
        #expect(coordinator.rootError == .activityPubRequiresSignIn(url: pageURL))
        #expect(openedExternally.isEmpty)
        #expect(router.destination == nil)
    }

    @Test @MainActor func navigatorShowsFailureNoticeForAuthenticatedUnresolvedObjectWithoutLoopingToSafari() async throws {
        let auth = ColdStartAuthStub(isAuthenticated: true)
        let coordinator = NavigationCoordinator()
        var openedExternally: [URL] = []
        let router = ExternalURLRouter(systemOpener: { openedExternally.append($0) })
        let pageURL = "https://example.org/outbox"

        let task = try #require(
            DeepLinkNavigator.open(
                .activityPubObject(pageURL: pageURL, activityPubURL: nil),
                authManager: auth,
                navigationCoordinator: coordinator,
                externalURLRouter: router,
                activityPubDependencies: DeepLinkNavigator.ActivityPubDependencies(
                    resolveObject: { _, _ in nil },
                    waitForSessionReady: {}
                )
            )
        )

        await task.value

        #expect(!coordinator.isResolvingActivityPubRoute)
        #expect(coordinator.rootError == .activityPubResolutionFailed(url: pageURL))
        #expect(openedExternally.isEmpty)
        #expect(router.destination == nil)
    }

    @Test @MainActor func navigatorShowsNetworkErrorNoticeOnTransportFailure() async throws {
        let auth = ColdStartAuthStub(isAuthenticated: true)
        let coordinator = NavigationCoordinator()
        let router = ExternalURLRouter()
        let pageURL = "https://mastodon.social/@gargron"
        let apURL = "https://mastodon.social/users/gargron"

        let task = try #require(
            DeepLinkNavigator.open(
                .activityPubObject(pageURL: pageURL, activityPubURL: apURL),
                authManager: auth,
                navigationCoordinator: coordinator,
                externalURLRouter: router,
                activityPubDependencies: DeepLinkNavigator.ActivityPubDependencies(
                    resolveObject: { _, _ in throw ActivityPubStubError.networkUnavailable },
                    waitForSessionReady: {}
                )
            )
        )

        await task.value

        #expect(!coordinator.isResolvingActivityPubRoute)
        #expect(
            coordinator.rootError == .activityPubNetworkError(
                pageURL: pageURL,
                activityPubURL: apURL
            )
        )
    }

    @Test @MainActor func navigatorShowsRetryableNetworkErrorWhenSessionLoadNeverCompletes() async throws {
        let auth = ColdStartAuthStub(isAuthenticated: false, isLoading: true)
        let coordinator = NavigationCoordinator()
        let router = ExternalURLRouter()
        let pageURL = "https://mastodon.social/@gargron"
        let clock = ManualClock()

        let task = try #require(
            DeepLinkNavigator.open(
                .activityPubObject(pageURL: pageURL, activityPubURL: nil),
                authManager: auth,
                navigationCoordinator: coordinator,
                externalURLRouter: router,
                activityPubDependencies: DeepLinkNavigator.ActivityPubDependencies(
                    resolveObject: { _, _ in nil },
                    waitForSessionReady: {
                        await DeepLinkNavigator.waitForSessionLoad(
                            authManager: auth,
                            pollInterval: .milliseconds(5),
                            maxWait: .milliseconds(15),
                            clock: clock
                        )
                    }
                )
            )
        )

        await task.value

        #expect(clock.now.offset == .milliseconds(15))
        #expect(!coordinator.isResolvingActivityPubRoute)
        #expect(
            coordinator.rootError == .activityPubNetworkError(
                pageURL: pageURL,
                activityPubURL: nil
            )
        )
    }

    @Test @MainActor func waitForSessionLoadDoesNotWaitOnceAuthenticatedEvenIfTheViewerIsStillLoading() async {
        let auth = ColdStartAuthStub(isAuthenticated: true, isLoading: true)
        let clock = ManualClock()

        await DeepLinkNavigator.waitForSessionLoad(authManager: auth, clock: clock)

        #expect(clock.now.offset == .zero)
    }
}
