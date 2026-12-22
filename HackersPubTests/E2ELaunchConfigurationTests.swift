#if DEBUG
    import Foundation
    @testable import HackersPub
    import Testing
    import UIKit
    import WebKit

    struct E2ELaunchArgumentTests {
        private typealias Configuration = E2ELaunchConfiguration

        @Test(arguments: [
            ("http://localhost:18620", "http://localhost:18620", "localhost:18620"),
            ("HTTP://LOCALHOST:18620/", "http://localhost:18620", "localhost:18620"),
            ("http://127.0.0.1:8080", "http://127.0.0.1:8080", "127.0.0.1:8080"),
            ("http://localhost", "http://localhost", "localhost"),
            ("http://localhost:80", "http://localhost", "localhost")
        ])
        func acceptsLoopbackHTTP(argument: String, baseURL: String, handleHost: String) throws {
            let override = try #require(try Configuration.override(arguments: ["App", "-HPOriginOverride", argument]))

            #expect(override.origin.baseURL.absoluteString == baseURL)
            #expect(override.origin.handleHost == handleHost)
            #expect(override.origin.graphQLURL.absoluteString == "\(baseURL)/graphql")
            #expect(override.sessionToken == nil)
        }

        @Test(arguments: [
            "https://localhost:18620",
            "https://hackers.pub",
            "http://hackers.pub",
            "http://staging.example:18620",
            "http://192.168.0.10:18620",
            "http://0.0.0.0:18620",
            "http://localhost.example:18620",
            "http://127.0.0.1.example",
            "http://localhost:18620@hackers.pub",
            "http://user@localhost:18620",
            "http://localhost:0",
            "http://localhost:70000",
            "http://localhost:18620/graphql",
            "http://localhost:18620?x=1",
            "http://localhost:18620#x",
            "localhost:18620",
            "//localhost:18620",
            "file://localhost/"
        ])
        func rejectsEverythingElse(argument: String) {
            #expect(throws: Configuration.ArgumentError.originIsNotLoopbackHTTP(argument)) {
                try Configuration.override(arguments: ["App", "-HPOriginOverride", argument])
            }
        }

        @Test func theSessionTokenNeedsTheOverride() throws {
            #expect(throws: Configuration.ArgumentError.sessionTokenWithoutOrigin) {
                try Configuration.override(arguments: ["App", "-HPE2ESessionToken", "token"])
            }
            let override = try Configuration.override(arguments: [
                "App", "-HPE2ESessionToken", "token", "-HPOriginOverride", "http://localhost:18620"
            ])
            #expect(override == .local(sessionToken: "token"))
        }

        @Test func missingValuesAreErrorsAndNoArgumentsMeansNoOverride() throws {
            #expect(throws: Configuration.ArgumentError.missingValue(argument: "-HPOriginOverride")) {
                try Configuration.override(arguments: ["App", "-HPOriginOverride"])
            }
            #expect(throws: Configuration.ArgumentError.missingValue(argument: "-HPOriginOverride")) {
                try Configuration.override(arguments: ["App", "-HPOriginOverride", "-HPE2ESessionToken", "token"])
            }
            #expect(try Configuration.override(arguments: ["App"]) == nil)
            #expect(Configuration.current == nil)
            #expect(Configuration.apolloCacheFileName == nil)
        }

        @Test func accountsDoNotShareAnApolloCache() {
            let names = ["user01", "user02", nil].map { token in
                Configuration.$scopedOverride.withValue(.local(sessionToken: token)) {
                    Configuration.apolloCacheFileName
                }
            }
            #expect(Set(names).count == 3)
            #expect(!names.contains(ApolloCacheConfiguration.fileName))
        }

        @Test func theSessionStoreStartsWithTheInjectedTokenAndForgetsIt() async {
            let store = E2ESessionStore(sessionToken: "token")
            #expect(await store.get(key: "sessionToken") == "token")
            #expect(await store.delete(key: "sessionToken", matchingValue: "other") == false)
            #expect(await store.delete(key: "sessionToken", matchingValue: "token"))
            #expect(await store.get(key: "sessionToken") == nil)

            let marker = SessionInvalidationMarker(token: "token")
            await store.markPending(marker)
            #expect(await store.pendingMarker() == marker)
            await store.clearPending(SessionInvalidationMarker(token: "other"))
            #expect(await store.pendingMarker() == marker)
            await store.clearPending(marker)
            #expect(await store.pendingMarker() == nil)
        }
    }

    /// Every session here ends in `CatchAllProtocol`, so nothing can leave the process even if the blocker fails.
    struct ProductionRequestBlockerTests {
        private static let productionURLs = [
            "https://hackers.pub/graphql",
            "http://HACKERS.PUB:8080/",
            "https://hackers.pub./",
            "https://www.hackers.pub/",
            "https://media.eu.hackers.pub/a.webp",
            "wss://hackers.pub/socket"
        ]
        private static let otherURLs = [
            "http://localhost:18620/graphql",
            "http://127.0.0.1:18620/media/a.webp",
            "https://nothackers.pub/",
            "https://hackers.pub.example/",
            "https://remote.example/?next=https://hackers.pub/",
            "hackerspub://@alice@hackers.pub"
        ]

        @Test(arguments: productionURLs)
        func recognizesProduction(rawURL: String) throws {
            let url = try #require(URL(string: rawURL))
            #expect(ProductionRequestBlocker.isProduction(url))
            #expect(ProductionRequestBlocker.canInit(with: URLRequest(url: url)))
        }

        @Test(arguments: otherURLs)
        func leavesOtherHostsAlone(rawURL: String) throws {
            #expect(try !ProductionRequestBlocker.isProduction(#require(URL(string: rawURL))))
        }

        @Test func sessionsFailProductionRequestsLogThemAndLetLocalhostThrough() async throws {
            let session = E2ELaunchConfiguration.$scopedOverride.withValue(.local()) { makeSession() }
            let blockedPath = "/blocked-\(UUID().uuidString)"
            let countBefore = E2ELaunchConfiguration.blockedProductionRequestCount

            await #expect(throws: URLError.self) {
                try await session.data(from: #require(URL(string: "https://media.hackers.pub\(blockedPath)")))
            }
            let (body, _) = try await session.data(from: #require(URL(string: "http://localhost:18620/graphql")))

            #expect(body == CatchAllProtocol.body)
            #expect(E2ELaunchConfiguration.blockedProductionRequestCount > countBefore)
            let log = try String(contentsOf: BlockedProductionRequestLog.shared.fileURL, encoding: .utf8)
            #expect(log.contains("https://media.hackers.pub\(blockedPath)\n"))
            #expect(!log.contains("http://localhost:18620/graphql"))
        }

        @Test func redirectsToProductionAreBlocked() async throws {
            let session = E2ELaunchConfiguration.$scopedOverride.withValue(.local()) { makeSession() }

            await #expect(throws: URLError.self) {
                try await session.data(from: #require(URL(string: "http://localhost:18620/redirect")))
            }
        }

        @Test func withoutAnOverrideSessionsAreUntouched() async throws {
            let (body, _) = try await makeSession().data(from: #require(URL(string: "https://hackers.pub/graphql")))
            #expect(body == CatchAllProtocol.body)
        }

        @Test func theRedirectProbeIsBlockedToo() async throws {
            let url = try #require(URL(string: "https://hackers.pub/@alice"))
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [CatchAllProtocol.self]

            let open = RedirectURLProbe(configuration: configuration)
            let blocked = E2ELaunchConfiguration.$scopedOverride.withValue(.local()) {
                RedirectURLProbe(configuration: configuration)
            }

            #expect(try await open.redirectedURL(from: url) == url)
            #expect(try await blocked.redirectedURL(from: url) == nil)
        }

        private func makeSession() -> URLSession {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [CatchAllProtocol.self]
            E2ELaunchConfiguration.installBlocker(in: configuration)
            return URLSession(configuration: configuration)
        }
    }

    @MainActor
    struct ProductionExitTests {
        private let production = URL(string: "https://hackers.pub/@alice")!
        private let elsewhere = URL(string: "https://remote.example/@zoe")!
        private let local = URL(string: "http://localhost:18620/@alice")!

        @Test func onlyLoopbackPagesLeaveTheAppUnderTheOverride() async {
            let presenter = RecordingShareSheetPresenter()
            let caller = ShareSheetPresentationCaller(presenter: presenter)
            var systemOpened: [URL] = []
            let router = ExternalURLRouter(systemOpener: { systemOpened.append($0) })

            await E2ELaunchConfiguration.$scopedOverride.withValue(.local()) {
                router.open(production)
                router.openInApp(production)
                // A page elsewhere could redirect to production inside Safari.
                router.open(elsewhere)
                router.openInApp(elsewhere)
                #expect(router.destination == nil)
                #expect(systemOpened.isEmpty)
                #expect(SafariPreviewPolicy.url(for: production) == nil)
                #expect(SafariPreviewPolicy.url(for: elsewhere) == nil)
                #expect(SafariPreviewPolicy.url(for: local) == local)
                #expect(!HTMLWebNavigationPolicy.isAllowedUserURL(production))
                #expect(HTMLWebNavigationPolicy.isAllowedUserURL(elsewhere))
                #expect(await caller.present(items: [production]) == nil)
                #expect(presenter.presentedItemCounts.isEmpty)
                #expect(await caller.present(items: [elsewhere]) == nil)
                #expect(presenter.presentedItemCounts.isEmpty)
                #expect(await caller.present(items: [local]) == nil)
                #expect(presenter.presentedItemCounts == [1])
            }

            router.openInApp(production)
            #expect(router.destination?.url == production)
            #expect(SafariPreviewPolicy.url(for: production) == production)
            #expect(HTMLWebNavigationPolicy.isAllowedUserURL(production))
            #expect(await caller.present(items: [production]) == nil)
            #expect(presenter.presentedItemCounts == [1, 1])
        }

        /// A custom scheme keeps the test off the network; the rule matches hosts under any scheme.
        @Test func webViewsLoadNothingFromProductionUnderTheOverride() async throws {
            try await E2EWebContentBlocker.shared.prepare()
            let blocked = E2ELaunchConfiguration.$scopedOverride.withValue(.local()) { HTMLWebSecurityConfiguration.make() }

            #expect(try await hostsLoaded(with: blocked) == ["localhost", "nothackers.pub"])
            #expect(try await hostsLoaded(with: HTMLWebSecurityConfiguration.make())
                == ["hackers.pub", "localhost", "media.hackers.pub", "nothackers.pub"])
        }

        private func hostsLoaded(with configuration: WKWebViewConfiguration) async throws -> Set<String> {
            let handler = HostRecordingSchemeHandler()
            configuration.setURLSchemeHandler(handler, forURLScheme: "e2e-test")
            let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 100, height: 100), configuration: configuration)
            let images = ["hackers.pub", "media.hackers.pub", "localhost", "nothackers.pub"]
                .map { "<img src='e2e-test://\($0)/image.png'>" }
                .joined()
            webView.loadHTMLString("<html><body>\(images)</body></html>", baseURL: nil)

            // The load event waits for every image, blocked or not.
            let deadline = ContinuousClock.now + .seconds(120)
            repeat {
                try await Task.sleep(for: .milliseconds(50))
            } while webView.isLoading && ContinuousClock.now < deadline
            #expect(!webView.isLoading)
            return handler.hosts
        }
    }

    @MainActor
    private final class HostRecordingSchemeHandler: NSObject, WKURLSchemeHandler {
        private(set) var hosts: Set<String> = []

        func webView(_: WKWebView, start task: any WKURLSchemeTask) {
            if let host = task.request.url?.host { hosts.insert(host) }
            task.didFailWithError(URLError(.cancelled))
        }

        func webView(_: WKWebView, stop _: any WKURLSchemeTask) {}
    }

    @MainActor
    private final class RecordingShareSheetPresenter: ShareSheetPresenting {
        private(set) var presentedItemCounts: [Int] = []

        func present(
            items: [Any],
            from _: UIView?,
            in _: UIWindow?
        ) async -> ShareSheetPresentationError? {
            presentedItemCounts.append(items.count)
            return nil
        }
    }

    /// Answers every request itself; `/redirect` points at production.
    private final class CatchAllProtocol: URLProtocol {
        static let body = Data("reached".utf8)

        override class func canInit(with _: URLRequest) -> Bool {
            true
        }

        override class func canonicalRequest(for request: URLRequest) -> URLRequest {
            request
        }

        override func startLoading() {
            guard let url = request.url, let client else { return }
            let redirects = url.path == "/redirect"
            guard let response = HTTPURLResponse(
                url: url,
                statusCode: redirects ? 302 : 200,
                httpVersion: nil,
                headerFields: redirects ? ["Location": "https://hackers.pub/"] : nil
            ) else { return }

            if redirects, let target = URL(string: "https://hackers.pub/") {
                client.urlProtocol(self, wasRedirectedTo: URLRequest(url: target), redirectResponse: response)
            } else {
                client.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client.urlProtocol(self, didLoad: Self.body)
            }
            client.urlProtocolDidFinishLoading(self)
        }

        override func stopLoading() {}
    }
#endif
