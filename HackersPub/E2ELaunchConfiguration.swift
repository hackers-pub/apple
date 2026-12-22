#if DEBUG
    import CryptoKit
    import Foundation
    import Kingfisher
    import Synchronization
    import SwiftUI
    import WebKit

    /// Points a Debug launch at a local backend and keeps it away from production.
    ///
    /// Launch arguments:
    ///   -HPOriginOverride http://localhost:18620
    ///   -HPE2ESessionToken <session id>   (optional; needs the override)
    ///
    /// Bad arguments stop the launch: falling back to production is the one outcome a test must never get.
    enum E2ELaunchConfiguration {
        struct Override: Equatable, Sendable {
            let origin: AppOrigin
            let sessionToken: String?
        }

        enum ArgumentError: Error, Equatable {
            case missingValue(argument: String)
            case originIsNotLoopbackHTTP(String)
            case sessionTokenWithoutOrigin
        }

        static let originArgument = "-HPOriginOverride"
        static let sessionTokenArgument = "-HPE2ESessionToken"
        private static let loopbackHosts: Set<String> = ["localhost", "127.0.0.1"]

        /// Lets a unit test run code as if the app had been launched with an override.
        @TaskLocal static var scopedOverride: Override?

        static var current: Override? {
            scopedOverride ?? launched
        }

        private static let launched: Override? = {
            do {
                return try override(arguments: ProcessInfo.processInfo.arguments)
            } catch {
                fatalError("Invalid E2E launch arguments: \(error)")
            }
        }()

        /// Also appended to `Caches/e2e-blocked.log`. WebKit does not report what its rule list blocks,
        /// so subresources blocked inside web views are missing from both.
        static var blockedProductionRequestCount: Int {
            BlockedProductionRequestLog.shared.count
        }

        static func override(arguments: [String]) throws -> Override? {
            let token = try value(of: sessionTokenArgument, in: arguments)
            guard let rawOrigin = try value(of: originArgument, in: arguments) else {
                if token != nil { throw ArgumentError.sessionTokenWithoutOrigin }
                return nil
            }
            guard let origin = loopbackOrigin(rawOrigin) else {
                throw ArgumentError.originIsNotLoopbackHTTP(rawOrigin)
            }
            return Override(origin: origin, sessionToken: token)
        }

        private static func value(of argument: String, in arguments: [String]) throws -> String? {
            guard let index = arguments.firstIndex(of: argument) else { return nil }
            guard let value = arguments[(index + 1)...].first, !value.isEmpty, !value.hasPrefix("-") else {
                throw ArgumentError.missingValue(argument: argument)
            }
            return value
        }

        private static func loopbackOrigin(_ rawValue: String) -> AppOrigin? {
            guard let components = URLComponents(string: rawValue),
                  components.scheme?.lowercased() == "http",
                  let host = components.host?.lowercased(),
                  loopbackHosts.contains(host),
                  components.port.map({ (1 ... 65535).contains($0) }) ?? true,
                  components.user == nil,
                  components.password == nil,
                  components.query == nil,
                  components.fragment == nil,
                  ["", "/"].contains(components.path)
            else { return nil }

            var origin = URLComponents()
            origin.scheme = "http"
            origin.host = host
            origin.port = components.port == 80 ? nil : components.port
            return origin.url.map(AppOrigin.init(baseURL:))
        }

        // MARK: Keeping requests away from production

        /// Covers `URLSession.shared`, which uploads and image saving use, and Kingfisher.
        /// Sessions with their own configuration call `installBlocker(in:)`.
        static func installAtLaunch() {
            guard current != nil else { return }
            BlockedProductionRequestLog.shared.createFile()
            URLProtocol.registerClass(ProductionRequestBlocker.self)
            let downloader = KingfisherManager.shared.downloader
            let configuration = downloader.sessionConfiguration
            installBlocker(in: configuration)
            downloader.sessionConfiguration = configuration
        }

        static func installBlocker(in configuration: URLSessionConfiguration) {
            guard current != nil else { return }
            configuration.protocolClasses = [ProductionRequestBlocker.self] + (configuration.protocolClasses ?? [])
        }

        /// For URLs that leave the app's own networking: Safari, link previews and the share sheet.
        /// Only loopback pages may leave, because any other page could redirect to production out of reach
        /// of the blockers.
        static func refusesToOpen(_ url: URL) -> Bool {
            guard current != nil else { return false }
            if refusesProduction(url) { return true }
            guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) else { return false }
            return !loopbackHosts.contains(url.host?.lowercased() ?? "")
        }

        /// For links that the app may still open on its own screens.
        static func refusesProduction(_ url: URL) -> Bool {
            guard current != nil, ProductionRequestBlocker.isProduction(url) else { return false }
            BlockedProductionRequestLog.shared.record(url)
            return true
        }

        /// One cache per account, so neither production data nor another account's data shows up.
        static var apolloCacheFileName: String? {
            current.map { override in
                let account = SHA256.hash(data: Data((override.sessionToken ?? "guest").utf8))
                    .prefix(8)
                    .map { String(format: "%02x", $0) }
                    .joined()
                return "apollo_cache.e2e-\(account).sqlite"
            }
        }
    }

    /// Fails every request to production before it leaves the process.
    final class ProductionRequestBlocker: URLProtocol {
        static func isProduction(_ url: URL) -> Bool {
            guard let scheme = url.scheme?.lowercased(), ["http", "https", "ws", "wss"].contains(scheme),
                  var host = url.host?.lowercased()
            else { return false }
            if host.hasSuffix(".") { host.removeLast() }
            let productionHost = AppOrigin.production.host
            return host == productionHost || host.hasSuffix(".\(productionHost)")
        }

        override class func canInit(with request: URLRequest) -> Bool {
            request.url.map(isProduction) ?? false
        }

        override class func canonicalRequest(for request: URLRequest) -> URLRequest {
            request
        }

        override func startLoading() {
            if let url = request.url {
                BlockedProductionRequestLog.shared.record(url)
            }
            client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
        }

        override func stopLoading() {}
    }

    final class BlockedProductionRequestLog: Sendable {
        static let shared = BlockedProductionRequestLog(
            fileURL: URL.cachesDirectory.appending(path: "e2e-blocked.log")
        )

        let fileURL: URL
        private let recorded = Mutex(0)

        init(fileURL: URL) {
            self.fileURL = fileURL
        }

        var count: Int {
            recorded.withLock { $0 }
        }

        /// An empty file proves that the blocker was installed and had nothing to block.
        func createFile() {
            recorded.withLock { _ in append("") }
        }

        func record(_ url: URL) {
            recorded.withLock { count in
                count += 1
                append("\(Date.now.ISO8601Format()) \(url.absoluteString)\n")
            }
        }

        private func append(_ line: String) {
            do {
                if !FileManager.default.fileExists(atPath: fileURL.path) {
                    try Data().write(to: fileURL)
                }
                let handle = try FileHandle(forWritingTo: fileURL)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: Data(line.utf8))
            } catch {
                NSLog("Could not write \(fileURL.lastPathComponent): \(error)")
            }
        }
    }

    /// WebKit loads in another process, out of reach of `URLProtocol`.
    @MainActor
    final class E2EWebContentBlocker {
        static let shared = E2EWebContentBlocker()

        nonisolated static let rules = #"""
        [{
            "trigger": {"url-filter": "^[^:]+://([^/?#]*[.@])?hackers\\.pub\\.?[:/]"},
            "action": {"type": "block"}
        }]
        """#

        private var ruleList: WKContentRuleList?

        var isReady: Bool {
            ruleList != nil
        }

        func prepare() async throws {
            guard ruleList == nil else { return }
            ruleList = try await WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: "e2e-production-blocker",
                encodedContentRuleList: Self.rules
            )
        }

        func install(in configuration: WKWebViewConfiguration) {
            guard E2ELaunchConfiguration.current != nil else { return }
            guard let ruleList else {
                fatalError("A web view was created before the production blocker was ready")
            }
            configuration.userContentController.add(ruleList)
        }
    }

    /// Holds the interface back until web views can be protected. Without an override it is transparent.
    struct E2EPreparationGate<Content: View>: View {
        @ViewBuilder let content: Content
        @State private var isReady = E2EWebContentBlocker.shared.isReady

        var body: some View {
            if E2ELaunchConfiguration.current == nil {
                content
            } else if isReady {
                content.environment(\.openURL, OpenURLAction { url in
                    E2ELaunchConfiguration.refusesToOpen(url) ? .handled : .systemAction
                })
            } else {
                ProgressView().task {
                    do {
                        try await E2EWebContentBlocker.shared.prepare()
                        isReady = true
                    } catch {
                        fatalError("Could not compile the production blocker: \(error)")
                    }
                }
            }
        }
    }

    /// Replaces the Keychain and the persisted sign-out marker while an override is active, so a local
    /// session is never stored and a stored production session is never sent to the local backend.
    actor E2ESessionStore: SessionCredentialStore, SessionInvalidationStore {
        static let launched: E2ESessionStore? = E2ELaunchConfiguration.current.map {
            E2ESessionStore(sessionToken: $0.sessionToken)
        }

        private var values: [String: String]
        private var marker: SessionInvalidationMarker?

        init(sessionToken: String?) {
            values = sessionToken.map { ["sessionToken": $0] } ?? [:]
        }

        func save(key: String, value: String) {
            values[key] = value
        }

        func get(key: String) -> String? {
            values[key]
        }

        func delete(key: String) {
            values[key] = nil
        }

        func delete(key: String, matchingValue: String) -> Bool {
            guard values[key] == matchingValue else { return false }
            values[key] = nil
            return true
        }

        func pendingMarker() -> SessionInvalidationMarker? {
            marker
        }

        func markPending(_ marker: SessionInvalidationMarker) {
            self.marker = marker
        }

        func clearPending(_ marker: SessionInvalidationMarker) {
            guard self.marker == marker else { return }
            self.marker = nil
        }

        func clearPending() {
            marker = nil
        }
    }
#endif
