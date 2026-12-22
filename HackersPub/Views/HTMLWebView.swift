import SafariServices
import SwiftUI
import WebKit

// MARK: - Content Hash for Deduplication

/// Generates a stable hash key from all inputs that affect rendered output,
/// used to skip redundant `loadHTMLString` calls and cache computed heights.
struct HTMLContentKey: Equatable, Hashable {
    let measurementVersion: Int
    let html: String
    let fontName: String
    let sizeMultiplier: Double
    let useSystemDynamicType: Bool
    let dynamicTypeSize: DynamicTypeSize
    let availableWidth: CGFloat

    static func quantizedWidth(_ width: CGFloat) -> CGFloat {
        guard width.isFinite, width > 0 else { return 0 }
        return width.rounded(.toNearestOrAwayFromZero)
    }

    func withAvailableWidth(_ width: CGFloat) -> HTMLContentKey {
        HTMLContentKey(
            measurementVersion: measurementVersion,
            html: html,
            fontName: fontName,
            sizeMultiplier: sizeMultiplier,
            useSystemDynamicType: useSystemDynamicType,
            dynamicTypeSize: dynamicTypeSize,
            availableWidth: Self.quantizedWidth(width)
        )
    }
}

/// Identifies the rendered document independent of layout width so width changes
/// re-measure in place without reloading the HTML document.
struct HTMLWebDocumentKey: Equatable, Hashable {
    let measurementVersion: Int
    let html: String
    let fontName: String
    let sizeMultiplier: Double
    let useSystemDynamicType: Bool
    let dynamicTypeSize: DynamicTypeSize
    let suppressLongPressInteractions: Bool

    func contentKey(availableWidth: CGFloat) -> HTMLContentKey {
        HTMLContentKey(
            measurementVersion: measurementVersion,
            html: html,
            fontName: fontName,
            sizeMultiplier: sizeMultiplier,
            useSystemDynamicType: useSystemDynamicType,
            dynamicTypeSize: dynamicTypeSize,
            availableWidth: HTMLContentKey.quantizedWidth(availableWidth)
        )
    }
}

// MARK: - Height Cache

/// Thread-safe, in-memory cache mapping content keys to measured heights.
/// Avoids repeated `evaluateJavaScript("document.body.scrollHeight")` calls
/// for content that has already been laid out.
final class HTMLHeightCache: @unchecked Sendable {
    static let shared = HTMLHeightCache()

    private let lock = NSLock()
    private var store: [HTMLContentKey: CGFloat] = [:]
    private let maxEntries = 200

    func height(for key: HTMLContentKey) -> CGFloat? {
        lock.lock()
        defer { lock.unlock() }
        return store[key]
    }

    func setHeight(_ height: CGFloat, for key: HTMLContentKey) {
        lock.lock()
        defer { lock.unlock() }
        if store.count >= maxEntries {
            store.removeAll(keepingCapacity: true)
        }
        store[key] = height
    }
}

final class LayoutObservingHTMLWebView: WKWebView {
    var onWidthChange: ((CGFloat) -> Void)?
    private var lastObservedWidth: CGFloat = 0

    override func layoutSubviews() {
        super.layoutSubviews()
        let quantizedWidth = HTMLContentKey.quantizedWidth(bounds.width)
        guard quantizedWidth != lastObservedWidth else { return }
        lastObservedWidth = quantizedWidth
        onWidthChange?(quantizedWidth)
    }
}

struct HTMLWebView: UIViewRepresentable {
    private static let linkPressFallbackWindow: TimeInterval = 4.0

    let html: String
    @Binding var height: CGFloat
    var authManager: AuthManager?
    var navigationCoordinator: NavigationCoordinator?
    var externalURLRouter: ExternalURLRouter?
    var suppressLongPressInteractions: Bool = false
    var onAnchorsChange: (([HTMLWebAnchor]) -> Void)?
    @Environment(\.inAppLinkOpener) private var inAppLinkOpener
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject private var fontSettings = FontSettingsManager.shared

    // MARK: - UIViewRepresentable

    func makeUIView(context: Context) -> WKWebView {
        let configuration = HTMLWebSecurityConfiguration.make()
        configuration.userContentController.add(context.coordinator, name: "linkPressHandler")
        configuration.userContentController.add(context.coordinator, name: "heightHandler")

        let webView = LayoutObservingHTMLWebView(frame: .zero, configuration: configuration)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.delegate = context.coordinator
        webView.scrollView.bounces = false
        webView.scrollView.alwaysBounceVertical = false
        webView.scrollView.alwaysBounceHorizontal = false
        webView.scrollView.contentInset = .zero
        webView.scrollView.scrollIndicatorInsets = .zero
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.panGestureRecognizer.isEnabled = false
        webView.scrollView.setContentOffset(.zero, animated: false)
        context.coordinator.webView = webView
        webView.onWidthChange = { [weak coordinator = context.coordinator] width in
            coordinator?.handleLayoutWidthChange(width)
        }

        // Replace WKWebView's built-in link menu with our own, which previews
        // and opens links through the app's routing.
        for interaction in webView.interactions where interaction is UIContextMenuInteraction {
            webView.removeInteraction(interaction)
        }
        let contextMenuInteraction = UIContextMenuInteraction(delegate: context.coordinator)
        webView.addInteraction(contextMenuInteraction)

        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        // Update coordinator reference
        context.coordinator.parent = self
        context.coordinator.inAppLinkOpener = inAppLinkOpener
        context.coordinator.webView = webView
        if let observingWebView = webView as? LayoutObservingHTMLWebView {
            observingWebView.onWidthChange = { [weak coordinator = context.coordinator] width in
                coordinator?.handleLayoutWidthChange(width)
            }
        }

        let documentKey = HTMLWebDocumentKey(
            measurementVersion: 7,
            html: html,
            fontName: fontSettings.selectedFontName,
            sizeMultiplier: fontSettings.fontSizeMultiplier,
            useSystemDynamicType: fontSettings.useSystemDynamicType,
            dynamicTypeSize: dynamicTypeSize,
            suppressLongPressInteractions: suppressLongPressInteractions
        )
        let renderInput = Coordinator.RenderInput(
            documentKey: documentKey,
            fontSize: fontSettings.scaledSize(for: .body),
            cssFontFamily: fontSettings.cssFontFamily
        )
        context.coordinator.syncRender(input: renderInput, in: webView)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        if let observingWebView = uiView as? LayoutObservingHTMLWebView {
            observingWebView.onWidthChange = nil
        }
        HTMLWebViewLifecycle.dismantle(uiView)
        coordinator.detach()
    }

    // MARK: - Coordinator

    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, UIScrollViewDelegate, UIContextMenuInteractionDelegate {
        struct RenderInput: Equatable {
            let documentKey: HTMLWebDocumentKey
            let fontSize: CGFloat
            let cssFontFamily: String
        }

        var parent: HTMLWebView
        var lastContentKey: HTMLContentKey?
        private(set) var loadedDocumentKey: HTMLWebDocumentKey?
        private(set) var pendingRenderInput: RenderInput?
        private var loadedRenderInput: RenderInput?
        private var reloadLimiter = HTMLWebProcessReloadLimiter()
        /// The document that ended its process too often. It stays blank until
        /// the limiter allows another load.
        private var refusedDocumentKey: HTMLWebDocumentKey?
        var now: () -> ContinuousClock.Instant = { .now }
        private(set) var lastObservedWidth: CGFloat = 0
        private(set) var documentLoadCount = 0
        weak var webView: WKWebView?
        var inAppLinkOpener: (any InAppLinkOpening)?
        private var anchors: [HTMLWebAnchor] = []
        private var renderSession = HTMLWebRenderSession()
        private var lastPressedLinkURL: URL?
        private var lastPressedLinkAt: Date = .distantPast
        private var pendingCommitURL: URL?
        private var pendingInitialDocumentLoads = 0

        init(_ parent: HTMLWebView) {
            self.parent = parent
        }

        func syncRender(input: RenderInput, in webView: WKWebView) {
            self.webView = webView
            let width = HTMLContentKey.quantizedWidth(webView.bounds.width)

            guard width > 0 else {
                pendingRenderInput = input
                return
            }

            if loadedDocumentKey == input.documentKey {
                pendingRenderInput = nil
                handleWidthTransition(to: width, for: input.documentKey, in: webView)
                return
            }

            loadUnlessRefused(input, width: width, in: webView)
        }

        private func loadUnlessRefused(_ input: RenderInput, width: CGFloat, in webView: WKWebView) {
            guard refusedDocumentKey != input.documentKey || reloadLimiter.allowsReload(at: now()) else { return }
            refusedDocumentKey = nil
            performDocumentLoad(input, width: width, in: webView)
        }

        func handleLayoutWidthChange(_ quantizedWidth: CGFloat) {
            guard quantizedWidth > 0, let webView else { return }

            if let pendingRenderInput {
                if loadedDocumentKey == pendingRenderInput.documentKey {
                    self.pendingRenderInput = nil
                    handleWidthTransition(
                        to: quantizedWidth,
                        for: pendingRenderInput.documentKey,
                        in: webView
                    )
                } else {
                    loadUnlessRefused(pendingRenderInput, width: quantizedWidth, in: webView)
                }
                return
            }

            guard let loadedDocumentKey else { return }
            handleWidthTransition(to: quantizedWidth, for: loadedDocumentKey, in: webView)
        }

        private func handleWidthTransition(
            to width: CGFloat,
            for documentKey: HTMLWebDocumentKey,
            in webView: WKWebView
        ) {
            guard width > 0, width != lastObservedWidth else { return }
            lastObservedWidth = width

            let resizedContentKey = documentKey.contentKey(availableWidth: width)
            lastContentKey = resizedContentKey

            guard let activeToken = renderSession.activeToken else { return }
            if let cached = HTMLHeightCache.shared.height(for: resizedContentKey),
               abs(parent.height - cached) > 0.5
            {
                DispatchQueue.main.async { [weak self] in
                    self?.applyCachedHeight(cached, for: activeToken, expectedWidth: width)
                }
            }
            measureAndApplyHeight(from: webView, token: activeToken)
        }

        private func performDocumentLoad(
            _ input: RenderInput,
            width: CGFloat,
            in webView: WKWebView
        ) {
            let contentKey = input.documentKey.contentKey(availableWidth: width)
            pendingRenderInput = nil
            loadedDocumentKey = input.documentKey
            loadedRenderInput = input
            lastObservedWidth = width
            lastContentKey = contentKey
            documentLoadCount += 1
            anchors = []

            let renderToken = beginRender(for: contentKey)

            if let cached = HTMLHeightCache.shared.height(for: contentKey),
               abs(parent.height - cached) > 0.5
            {
                DispatchQueue.main.async { [weak self] in
                    self?.applyCachedHeight(cached, for: renderToken, expectedWidth: width)
                }
            }

            var css = HTMLStyles.generateCSS(
                fontSize: input.fontSize,
                fontFamily: input.cssFontFamily
            )
            if input.documentKey.suppressLongPressInteractions {
                css += """

                body, body *:not(a):not(a *) {
                    -webkit-user-select: none !important;
                    user-select: none !important;
                }
                """
            }
            let sanitizedHTML = HTMLServerContentSanitizer.sanitize(input.documentKey.html)
            let styledHTML = HTMLStyles.wrapHTML(sanitizedHTML, css: css)

            let userContentController = webView.configuration.userContentController
            userContentController.removeAllUserScripts()
            let source = HTMLWebViewScriptBuilder.source(
                suppressLongPressInteractions: input.documentKey.suppressLongPressInteractions,
                renderGeneration: renderToken.generation
            )
            userContentController.addUserScript(WKUserScript(
                source: source,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            ))

            beginInitialDocumentLoad()
            webView.scrollView.setContentOffset(.zero, animated: false)
            let navigation = webView.loadHTMLString(styledHTML, baseURL: nil)
            bindNavigationIdentity(navigation, to: renderToken)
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
            if decision == .allowInitialDocument {
                pendingInitialDocumentLoads -= 1
            }
            return decision
        }

        @discardableResult
        func beginRender(for contentKey: HTMLContentKey) -> HTMLWebRenderToken {
            renderSession.begin(for: contentKey)
        }

        func bindNavigationIdentity(
            _ navigationIdentity: AnyObject?,
            to token: HTMLWebRenderToken
        ) {
            renderSession.bindNavigationIdentity(navigationIdentity, to: token)
        }

        func renderToken(
            forFinishedNavigationIdentity navigationIdentity: AnyObject?
        ) -> HTMLWebRenderToken? {
            renderSession.token(forFinishedNavigationIdentity: navigationIdentity)
        }

        func detach() {
            renderSession.invalidate()
            lastContentKey = nil
            loadedDocumentKey = nil
            refusedDocumentKey = nil
            loadedRenderInput = nil
            pendingRenderInput = nil
            lastObservedWidth = 0
            lastPressedLinkURL = nil
            lastPressedLinkAt = .distantPast
            pendingCommitURL = nil
            pendingInitialDocumentLoads = 0
            if let observingWebView = webView as? LayoutObservingHTMLWebView {
                observingWebView.onWidthChange = nil
            }
            webView = nil
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard let renderToken = renderToken(
                forFinishedNavigationIdentity: navigation
            ) else {
                return
            }

            measureAndApplyHeight(from: webView, token: renderToken)
            let delayedMeasurements: [TimeInterval] = [0.15, 0.4, 0.8, 1.5, 2.5, 4.0, 6.0]
            for delay in delayedMeasurements {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self, weak webView] in
                    guard let self, let webView else { return }
                    self.measureAndApplyHeight(from: webView, token: renderToken)
                }
            }
        }

        /// iOS can end the content process under memory pressure, which leaves
        /// the view blank. The document must be loaded again even though its key
        /// has not changed.
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            renderSession.invalidate()
            loadedDocumentKey = nil
            pendingInitialDocumentLoads = 0

            guard let input = pendingRenderInput ?? loadedRenderInput else { return }
            guard reloadLimiter.allowsReload(at: now()) else {
                refusedDocumentKey = input.documentKey
                return
            }
            syncRender(input: input, in: webView)
        }

        private func measureAndApplyHeight(
            from webView: WKWebView,
            token: HTMLWebRenderToken
        ) {
            guard renderSession.accepts(token) else { return }
            let measuredAtWidth = HTMLContentKey.quantizedWidth(webView.bounds.width)
            webView.evaluateJavaScript(
                """
                (function() {
                    var body = document.body;
                    var contentRoot = document.getElementById('content-root');
                    var bodyStyle = body ? window.getComputedStyle(body) : null;
                    var bodyPaddingTop = bodyStyle ? parseFloat(bodyStyle.paddingTop || '0') : 0;
                    var bodyPaddingBottom = bodyStyle ? parseFloat(bodyStyle.paddingBottom || '0') : 0;
                    var contentRect = contentRoot ? contentRoot.getBoundingClientRect() : null;
                    return Math.ceil(Math.max(
                        contentRoot ? contentRoot.scrollHeight : 0,
                        contentRoot ? contentRoot.offsetHeight : 0,
                        contentRect ? contentRect.height : 0
                    ) + bodyPaddingTop + bodyPaddingBottom + 8);
                })()
                """
            ) { [weak self, weak webView] result, _ in
                let measuredHeight: CGFloat?
                if let number = result as? NSNumber {
                    measuredHeight = CGFloat(truncating: number)
                } else if let doubleValue = result as? Double {
                    measuredHeight = CGFloat(doubleValue)
                } else if let intValue = result as? Int {
                    measuredHeight = CGFloat(intValue)
                } else {
                    measuredHeight = nil
                }

                guard let measuredHeight, measuredHeight > 0 else { return }

                DispatchQueue.main.async {
                    guard let self, let webView else { return }
                    let currentWidth = HTMLContentKey.quantizedWidth(webView.bounds.width)
                    guard currentWidth == measuredAtWidth else { return }
                    self.applyMeasuredHeight(measuredHeight, for: token)
                }
            }
        }

        @discardableResult
        func processHeightMessageBody(_ body: Any) -> Bool {
            guard let message = HTMLWebHeightMessage(body: body),
                  let measuredWidth = Self.measuredLayoutWidth(fromHeightMessageBody: body),
                  let token = renderSession.activeToken,
                  token.generation == message.generation
            else {
                return false
            }

            // A width-only resize keeps the render generation, so a message
            // measured at the previous width must not update the binding or
            // be cached under the new width.
            let currentWidth = webView?.bounds.width ?? token.contentKey.availableWidth
            guard Self.isMeasuredWidth(measuredWidth, currentFor: currentWidth) else {
                return false
            }

            guard applyMeasuredHeight(message.height, for: token) else { return false }
            if anchors != message.anchors {
                anchors = message.anchors
                parent.onAnchorsChange?(anchors)
            }
            return true
        }

        /// Compares width identities with the quantization `HTMLContentKey`
        /// uses for cache keys. WebKit may report a fractional layout width
        /// that differs slightly from the view bounds; that is tolerated while
        /// both round to the same key. A measurement in another bucket, even
        /// less than one point away, was taken at another width and would be
        /// cached under the wrong key.
        static func isMeasuredWidth(_ measuredWidth: CGFloat, currentFor currentWidth: CGFloat) -> Bool {
            guard measuredWidth.isFinite, measuredWidth > 0,
                  currentWidth.isFinite, currentWidth > 0
            else {
                return false
            }
            return HTMLContentKey.quantizedWidth(measuredWidth) == HTMLContentKey.quantizedWidth(currentWidth)
        }

        static func measuredLayoutWidth(fromHeightMessageBody body: Any) -> CGFloat? {
            guard let payload = body as? [String: Any],
                  let number = payload["width"] as? NSNumber
            else {
                return nil
            }
            let width = CGFloat(number.doubleValue)
            return width.isFinite && width > 0 ? width : nil
        }

        private func applyCachedHeight(
            _ cachedHeight: CGFloat,
            for token: HTMLWebRenderToken,
            expectedWidth: CGFloat
        ) {
            guard cachedHeight.isFinite,
                  cachedHeight > 0,
                  renderSession.accepts(token)
            else {
                return
            }
            let currentWidth = HTMLContentKey.quantizedWidth(
                webView?.bounds.width ?? expectedWidth
            )
            guard currentWidth == expectedWidth else { return }
            if abs(parent.height - cachedHeight) > 0.5 {
                parent.height = cachedHeight
            }
        }

        @discardableResult
        func applyMeasuredHeight(
            _ measuredHeight: CGFloat,
            for token: HTMLWebRenderToken
        ) -> Bool {
            guard measuredHeight.isFinite,
                  measuredHeight > 0,
                  renderSession.accepts(token)
            else {
                return false
            }

            let currentWidth = HTMLContentKey.quantizedWidth(
                webView?.bounds.width ?? token.contentKey.availableWidth
            )
            if currentWidth > 0 {
                let cacheKey = token.contentKey.withAvailableWidth(currentWidth)
                HTMLHeightCache.shared.setHeight(measuredHeight, for: cacheKey)
            }
            if abs(parent.height - measuredHeight) > 0.5 {
                parent.height = measuredHeight
            }
            return true
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            let offset = scrollView.contentOffset
            guard abs(offset.x) > 0.5 || abs(offset.y) > 0.5 else { return }
            scrollView.setContentOffset(.zero, animated: false)
        }

        func webView(
            _: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
        ) {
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
            case let .scroll(elementID):
                decisionHandler(.cancel)
                scroll(toElementID: elementID)
            case .cancel:
                decisionHandler(.cancel)
            }
        }

        func webView(
            _: WKWebView,
            createWebViewWith _: WKWebViewConfiguration,
            for _: WKNavigationAction,
            windowFeatures _: WKWindowFeatures
        ) -> WKWebView? {
            // Never create a secondary browsing surface from remote markup.
            nil
        }

        func userContentController(
            _: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            if message.name == "linkPressHandler" {
                guard let rawURL = message.body as? String,
                      !rawURL.isEmpty,
                      let pressedURL = normalizedURL(from: rawURL)
                else {
                    lastPressedLinkURL = nil
                    lastPressedLinkAt = .distantPast
                    return
                }

                lastPressedLinkURL = pressedURL
                lastPressedLinkAt = Date()
                return
            }

            if message.name == "heightHandler" {
                processHeightMessageBody(message.body)
            }
        }

        // MARK: - WKUIDelegate context menu (disabled — handled by UIContextMenuInteraction)

        func webView(
            _: WKWebView,
            contextMenuConfigurationForElement _: WKContextMenuElementInfo,
            completionHandler: @escaping @MainActor @Sendable (UIContextMenuConfiguration?) -> Void
        ) {
            completionHandler(nil)
        }

        // MARK: - UIContextMenuInteractionDelegate

        func contextMenuInteraction(
            _: UIContextMenuInteraction,
            configurationForMenuAtLocation _: CGPoint
        ) -> UIContextMenuConfiguration? {
            pendingCommitURL = fallbackPressedLinkURL()
            return pendingCommitURL.map { makeLinkContextMenuConfiguration(url: $0) }
        }

        func contextMenuInteraction(
            _: UIContextMenuInteraction,
            willPerformPreviewActionForMenuWith _: UIContextMenuConfiguration,
            animator: UIContextMenuInteractionCommitAnimating
        ) {
            guard let url = pendingCommitURL else { return }
            animator.addCompletion { [weak self] in
                self?.route(url: url)
            }
        }

        func contextMenuInteraction(
            _: UIContextMenuInteraction,
            willEndFor _: UIContextMenuConfiguration,
            animator _: UIContextMenuInteractionAnimating?
        ) {
            lastPressedLinkURL = nil
            lastPressedLinkAt = .distantPast
            pendingCommitURL = nil
        }

        func fallbackPressedLinkURL() -> URL? {
            guard Date().timeIntervalSince(lastPressedLinkAt) <= HTMLWebView.linkPressFallbackWindow,
                  let url = lastPressedLinkURL,
                  HTMLContentLink.isOpenable(url)
            else {
                return nil
            }
            return url
        }

        func normalizedURL(from rawURL: String) -> URL? {
            guard let url = HTMLURLNormalizer.normalize(rawURL),
                  HTMLContentLink.isOpenable(url)
            else {
                return nil
            }
            return url
        }

        func route(url: URL) {
            HTMLContentLink(
                inAppLinkOpener: inAppLinkOpener,
                authManager: parent.authManager,
                navigationCoordinator: parent.navigationCoordinator,
                externalURLRouter: parent.externalURLRouter
            ).open(url)
        }

        /// The web view shows its whole document, so the scroll view around it
        /// has to move.
        private func scroll(toElementID elementID: String) {
            Task { [weak self] in
                guard let webView = self?.webView else { return }
                let top = try? await webView.callAsyncJavaScript(
                    "return document.getElementById(id)?.getBoundingClientRect().top ?? null",
                    arguments: ["id": elementID],
                    contentWorld: .page
                )
                guard let top = top as? Double, let scrollView = webView.enclosingContentScrollView else { return }
                let offset = webView.convert(CGPoint(x: 0, y: top), to: scrollView).y
                let insets = scrollView.adjustedContentInset
                let lowest = scrollView.contentSize.height + insets.bottom - scrollView.bounds.height
                scrollView.setContentOffset(
                    CGPoint(x: scrollView.contentOffset.x, y: max(-insets.top, min(offset - insets.top, lowest))),
                    animated: !UIAccessibility.isReduceMotionEnabled
                )
            }
        }

        private func makeLinkContextMenuConfiguration(url: URL) -> UIContextMenuConfiguration {
            UIContextMenuConfiguration(
                identifier: nil,
                previewProvider: {
                    SafariPreviewPolicy.url(for: url).map { SFSafariViewController(url: $0) }
                },
                actionProvider: { [weak self] _ in
                    guard let self else { return UIMenu(children: []) }

                    let openAction = UIAction(
                        title: NSLocalizedString("sneakpeek.action.openLink", comment: "Open link"),
                        image: UIImage(systemName: "safari")
                    ) { _ in
                        self.route(url: url)
                    }

                    let shareAction = UIAction(
                        title: NSLocalizedString("sneakpeek.action.shareLink", comment: "Share link"),
                        image: UIImage(systemName: "square.and.arrow.up")
                    ) { [weak self] _ in
                        self?.presentShareSheet(items: [url])
                    }

                    return UIMenu(children: [openAction, shareAction])
                }
            )
        }

        private func presentShareSheet(items: [Any]) {
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let error = await ShareSheetPresentationCaller.shared.present(items: items, from: webView) {
                    presentErrorAlert(message: error.userFacingMessage)
                }
            }
        }

        private func presentErrorAlert(message: String) {
            guard let presenter = topViewController() else { return }

            let alert = UIAlertController(
                title: NSLocalizedString("actorRelation.error.title", comment: "Actor relation action error title"),
                message: message,
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: NSLocalizedString("compose.error.ok", comment: "OK button"), style: .default))
            presenter.present(alert, animated: true)
        }

        private func topViewController(startingAt root: UIViewController? = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .rootViewController) -> UIViewController?
        {
            guard let root else { return nil }

            if let presented = root.presentedViewController {
                return topViewController(startingAt: presented)
            }

            if let navigationController = root as? UINavigationController {
                return topViewController(startingAt: navigationController.visibleViewController)
            }

            if let tabBarController = root as? UITabBarController {
                return topViewController(startingAt: tabBarController.selectedViewController)
            }

            return root
        }
    }
}

private extension UIView {
    var enclosingContentScrollView: UIScrollView? {
        sequence(first: self, next: \.superview).dropFirst().lazy.compactMap { $0 as? UIScrollView }.first
    }
}
