import SwiftUI
import WebKit

struct FontSettingsSnapshot: Equatable {
    let fontName: String
    let sizeMultiplier: Double
    let useSystemDynamicType: Bool

    @MainActor
    init(from manager: FontSettingsManager) {
        fontName = manager.selectedFontName
        sizeMultiplier = manager.fontSizeMultiplier
        useSystemDynamicType = manager.useSystemDynamicType
    }
}

struct MarkdownPreviewView: UIViewRepresentable {
    let html: String
    @Binding var isLoading: Bool
    @ObservedObject private var fontSettings = FontSettingsManager.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(ExternalURLRouter.self) private var externalURLRouter
    @Environment(AuthManager.self) private var authManager
    @Environment(NavigationCoordinator.self) private var navigationCoordinator

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView(frame: .zero, configuration: HTMLWebSecurityConfiguration.make())
        #if DEBUG
            // WebKit's own link preview would load the page outside the production blocker.
            if E2ELaunchConfiguration.current != nil { webView.allowsLinkPreview = false }
        #endif
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        // Update the coordinator's binding reference
        context.coordinator.isLoading = $isLoading
        context.coordinator.externalURLRouter = externalURLRouter
        context.coordinator.authManager = authManager
        context.coordinator.navigationCoordinator = navigationCoordinator

        // Check if HTML or font settings have changed
        let currentFontSettings = FontSettingsSnapshot(from: fontSettings)
        let contentChanged = context.coordinator.lastHTML != html
        let fontChanged = context.coordinator.lastFontSettings != currentFontSettings
        let dynamicTypeChanged = context.coordinator.lastDynamicTypeSize != dynamicTypeSize

        if contentChanged || fontChanged || dynamicTypeChanged {
            context.coordinator.lastHTML = html
            context.coordinator.lastFontSettings = currentFontSettings
            context.coordinator.lastDynamicTypeSize = dynamicTypeSize
            let sanitizedHTML = HTMLServerContentSanitizer.sanitize(html)
            let css = HTMLStyles.generateComposePreviewCSS(
                fontSize: fontSettings.scaledSize(for: .body),
                fontFamily: fontSettings.cssFontFamily
            )
            let styledHTML = HTMLStyles.wrapHTML(sanitizedHTML, css: css)
            context.coordinator.load(styledHTML, in: webView)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(isLoading: $isLoading)
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        HTMLWebViewLifecycle.dismantle(uiView)
        coordinator.detach()
    }

    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var isLoading: Binding<Bool>
        var lastHTML: String = ""
        var lastFontSettings: FontSettingsSnapshot?
        var lastDynamicTypeSize: DynamicTypeSize?
        var externalURLRouter: ExternalURLRouter?
        private var pendingInitialDocumentLoads = 0
        private var loadedDocument: String?
        private var reloadLimiter = HTMLWebProcessReloadLimiter()
        var authManager: AuthManager?
        var navigationCoordinator: NavigationCoordinator?

        init(isLoading: Binding<Bool>) {
            self.isLoading = isLoading
        }

        func load(_ document: String, in webView: WKWebView) {
            loadedDocument = document
            beginInitialDocumentLoad()
            webView.loadHTMLString(document, baseURL: nil)
        }

        func beginInitialDocumentLoad() {
            pendingInitialDocumentLoads += 1
        }

        func navigationDecision(
            for request: HTMLWebNavigationRequest
        ) -> HTMLWebNavigationPolicy.Decision {
            let decision = HTMLWebNavigationPolicy.decision(
                for: request,
                allowsInitialDocumentLoad: pendingInitialDocumentLoads > 0
            )
            if decision == .allowInitialDocument, pendingInitialDocumentLoads > 0 {
                pendingInitialDocumentLoads -= 1
            }
            return decision
        }

        func detach() {
            loadedDocument = nil
            pendingInitialDocumentLoads = 0
        }

        func webView(_: WKWebView, didStartProvisionalNavigation _: WKNavigation!) {
            isLoading.wrappedValue = true
        }

        func webView(_: WKWebView, didFinish _: WKNavigation!) {
            isLoading.wrappedValue = false
        }

        func webView(_: WKWebView, didFail _: WKNavigation!, withError _: Error) {
            isLoading.wrappedValue = false
        }

        /// iOS can end the content process under memory pressure, which leaves
        /// the preview blank.
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            pendingInitialDocumentLoads = 0
            guard let loadedDocument, reloadLimiter.allowsReload() else {
                isLoading.wrappedValue = false
                return
            }
            load(loadedDocument, in: webView)
        }

        // swiftlint:disable:next line_length
        func webView(_: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            let kind: HTMLWebNavigationKind
            switch navigationAction.navigationType {
            case .linkActivated:
                kind = .linkActivated
            case .formSubmitted:
                kind = .formSubmitted
            default:
                kind = .other
            }
            let request = HTMLWebNavigationRequest(
                url: navigationAction.request.url,
                kind: kind,
                isMainFrame: navigationAction.targetFrame?.isMainFrame ?? false
            )

            switch navigationDecision(for: request) {
            case .allowInitialDocument:
                decisionHandler(.allow)
            case let .route(url):
                route(url: url)
                decisionHandler(.cancel)
            case .cancel:
                decisionHandler(.cancel)
            }
        }

        func route(url: URL) {
            guard HTMLWebNavigationPolicy.isAllowedUserURL(url) else { return }

            switch RendererLinkRoutingPolicy.action(
                for: url,
                hasNavigationCoordinator: navigationCoordinator != nil
            ) {
            case .consumeOwnedScheme:
                break
            case .inAppBrowser:
                (externalURLRouter ?? .shared).openInApp(url)
            case .external:
                (externalURLRouter ?? .shared).open(url)
            case .deepLink:
                if let navigationCoordinator {
                    DeepLinkNavigator.open(
                        url,
                        authManager: authManager ?? .shared,
                        navigationCoordinator: navigationCoordinator,
                        externalURLRouter: externalURLRouter ?? .shared
                    )
                }
            }
        }

        func webView(
            _: WKWebView,
            createWebViewWith _: WKWebViewConfiguration,
            for _: WKNavigationAction,
            windowFeatures _: WKWindowFeatures
        ) -> WKWebView? {
            nil
        }
    }
}
