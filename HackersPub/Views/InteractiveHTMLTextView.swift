import SafariServices
import SwiftUI
import UIKit

struct InteractiveHTMLTextView: UIViewRepresentable {
    private enum CommitTarget {
        case post(String)
        case link(URL)
    }

    let html: String
    @Binding var height: CGFloat
    let font: Font
    let color: Color
    var onTap: (() -> Void)?
    var authManager: AuthManager?
    var navigationCoordinator: NavigationCoordinator?
    var externalURLRouter: ExternalURLRouter?
    var sneakPeekPostId: String?
    var sneakPeekActorHandle: String?
    var sneakPeekShareURL: URL?
    let readMoreText: String?
    let attributedStringImporter: HTMLAttributedStringImporter

    @Environment(\.inAppLinkOpener) private var inAppLinkOpener
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject private var fontSettings = FontSettingsManager.shared

    init(
        html: String,
        height: Binding<CGFloat>,
        font: Font = .body,
        color: Color = .primary,
        onTap: (() -> Void)? = nil,
        authManager: AuthManager? = nil,
        navigationCoordinator: NavigationCoordinator? = nil,
        externalURLRouter: ExternalURLRouter? = nil,
        sneakPeekPostId: String? = nil,
        sneakPeekActorHandle: String? = nil,
        sneakPeekShareURL: URL? = nil,
        readMoreText: String? = nil,
        attributedStringImporter: HTMLAttributedStringImporter = .production
    ) {
        self.html = html
        _height = height
        self.font = font
        self.color = color
        self.onTap = onTap
        self.authManager = authManager
        self.navigationCoordinator = navigationCoordinator
        self.externalURLRouter = externalURLRouter
        self.sneakPeekPostId = sneakPeekPostId
        self.sneakPeekActorHandle = sneakPeekActorHandle
        self.sneakPeekShareURL = sneakPeekShareURL
        self.readMoreText = readMoreText
        self.attributedStringImporter = attributedStringImporter
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> UILabel {
        let label = SelfSizingHTMLLabel()
        label.backgroundColor = .clear
        label.numberOfLines = 0
        label.lineBreakMode = .byWordWrapping
        label.adjustsFontForContentSizeCategory = true
        label.isUserInteractionEnabled = true

        let tapRecognizer = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTap(_:))
        )
        tapRecognizer.delegate = context.coordinator
        label.addGestureRecognizer(tapRecognizer)
        label.addInteraction(UIContextMenuInteraction(delegate: context.coordinator))

        context.coordinator.label = label
        label.onHeightChange = { [weak coordinator = context.coordinator] measuredHeight in
            coordinator?.updateMeasuredHeight(measuredHeight)
        }
        return label
    }

    func updateUIView(_ label: UILabel, context: Context) {
        context.coordinator.parent = self
        context.coordinator.inAppLinkOpener = inAppLinkOpener
        if let selfSizingLabel = label as? SelfSizingHTMLLabel {
            selfSizingLabel.onHeightChange = { [weak coordinator = context.coordinator] measuredHeight in
                coordinator?.updateMeasuredHeight(measuredHeight)
            }
        }

        let cacheKey = HTMLTextRenderer.renderConfigurationKey(
            html: html,
            readMoreText: readMoreText,
            font: font,
            fontSettings: fontSettings,
            dynamicTypeSize: dynamicTypeSize,
            color: color
        )
        let bodyCacheKey: String? = if let readMoreText, !readMoreText.isEmpty {
            HTMLTextRenderer.renderConfigurationKey(
                html: html,
                font: font,
                fontSettings: fontSettings,
                dynamicTypeSize: dynamicTypeSize,
                color: color
            )
        } else {
            nil
        }
        let textStyle = HTMLTextRenderer.textStyle(for: font)
        let weight = HTMLTextRenderer.defaultWeight(for: textStyle)
        let uiFont = fontSettings.uiFont(for: textStyle, weight: weight)
        let uiColor = UIColor(color)

        context.coordinator.render(
            cacheKey: cacheKey,
            html: html,
            uiFont: uiFont,
            uiColor: uiColor,
            readMoreText: readMoreText,
            bodyCacheKey: bodyCacheKey
        )
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: UILabel,
        context: Context
    ) -> CGSize? {
        let targetWidth = max(proposal.width ?? uiView.bounds.width, 1)
        guard context.coordinator.hasRendered else {
            return CGSize(width: targetWidth, height: HTMLContentView.estimatedHeight(for: html))
        }
        let measuredHeight: CGFloat
        if let selfSizingLabel = uiView as? SelfSizingHTMLLabel {
            measuredHeight = selfSizingLabel.measuredHeight(for: targetWidth)
        } else {
            measuredHeight = uiView.sizeThatFits(
                CGSize(width: targetWidth, height: CGFloat.greatestFiniteMagnitude)
            ).height
        }
        return CGSize(width: targetWidth, height: measuredHeight)
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate, UIContextMenuInteractionDelegate {
        var parent: InteractiveHTMLTextView
        weak var label: SelfSizingHTMLLabel?
        private var renderTask: Task<Void, Never>?
        private var emojiTask: Task<Void, Never>?
        private var lastCacheKey: String?
        private var pendingCommitTarget: CommitTarget?
        private let relationshipMenu: HTMLRelationshipMenu
        var inAppLinkOpener: (any InAppLinkOpening)?
        private(set) var hasRendered = false
        private var renderGeneration = 0

        init(parent: InteractiveHTMLTextView, relationshipMenu: HTMLRelationshipMenu = HTMLRelationshipMenu()) {
            self.parent = parent
            self.relationshipMenu = relationshipMenu
            super.init()
            relationshipMenu.onError = { [weak self] error in
                self?.presentErrorAlert(message: error.localizedDescription)
            }
        }

        deinit {
            renderTask?.cancel()
            emojiTask?.cancel()
        }

        func render(
            cacheKey: String,
            html: String,
            uiFont: UIFont,
            uiColor: UIColor,
            readMoreText: String? = nil,
            bodyCacheKey: String? = nil
        ) {
            guard cacheKey != lastCacheKey else { return }
            lastCacheKey = cacheKey
            renderGeneration &+= 1
            renderTask?.cancel()
            emojiTask?.cancel()
            if let cached = HTMLAttributedStringCache.shared.value(for: cacheKey) {
                show(cached, html: html, uiFont: uiFont, contentKey: cacheKey)
                return
            }
            let importer = parent.attributedStringImporter

            renderTask = Task { [weak self] in
                guard let self else { return }
                do {
                    let attributed: NSAttributedString
                    if let readMoreText, !readMoreText.isEmpty {
                        let imported = try await importer(
                            cacheKey: bodyCacheKey ?? "\(cacheKey)#body",
                            html: html,
                            uiFont: uiFont,
                            uiColor: uiColor
                        )
                        attributed = HTMLTextRenderer.appendingReadMore(
                            readMoreText,
                            to: imported,
                            uiFont: uiFont
                        )
                        HTMLAttributedStringCache.shared.set(attributed, for: cacheKey)
                    } else {
                        attributed = try await importer(
                            cacheKey: cacheKey,
                            html: html,
                            uiFont: uiFont,
                            uiColor: uiColor
                        )
                    }
                    guard !Task.isCancelled else { return }
                    self.show(attributed, html: html, uiFont: uiFont, contentKey: cacheKey)
                } catch {
                    guard !Task.isCancelled else { return }
                    self.apply(attributedText: HTMLTextRenderer.visibleTextFallback(
                        html: html,
                        uiFont: uiFont,
                        uiColor: uiColor,
                        readMoreText: readMoreText
                    ))
                }
            }
        }

        /// Shows the text at once and puts the pictures of custom emoji in when they are loaded.
        private func show(_ text: NSAttributedString, html: String, uiFont: UIFont, contentKey: String) {
            let sources = HTMLCustomEmoji.sources(in: html)
            let known = CustomEmojiImages.inMemory(sources)
            apply(text, emoji: known, uiFont: uiFont, contentKey: contentKey)
            guard known.count < sources.count else { return }
            emojiTask = Task { [weak self] in
                let loaded = await CustomEmojiImages.load(sources)
                guard !Task.isCancelled, loaded.count > known.count else { return }
                self?.apply(text, emoji: loaded, uiFont: uiFont, contentKey: contentKey)
            }
        }

        private func apply(
            _ text: NSAttributedString,
            emoji: [String: UIImage],
            uiFont: UIFont,
            contentKey: String
        ) {
            // The text wraps differently with pictures, so its height is cached apart.
            let key = emoji.isEmpty ? contentKey : "\(contentKey)|\(emoji.keys.sorted().joined())"
            apply(
                attributedText: CustomEmojiImages.text(text, with: emoji, font: uiFont),
                spokenText: text,
                contentKey: key
            )
        }

        private func apply(
            attributedText: NSAttributedString,
            spokenText: NSAttributedString? = nil,
            contentKey: String? = nil
        ) {
            hasRendered = true
            label?.contentKey = contentKey
            label?.attributedText = attributedText
            updateAccessibility(for: spokenText ?? attributedText)
            label?.invalidateIntrinsicContentSize()
            label?.setNeedsLayout()
            label?.layoutIfNeeded()
            label?.reportHeightIfNeeded()
        }

        /// VoiceOver cannot reach links by position, so each one is an action.
        private func updateAccessibility(for attributedText: NSAttributedString) {
            guard let label else { return }
            let opensPost = parent.onTap != nil
            label.isAccessibilityElement = true
            label.accessibilityLabel = HTMLRuby.bracketed(attributedText).string
            label.accessibilityTraits = opensPost ? .button : .staticText
            label.onAccessibilityActivate = { [weak self] in
                guard let onTap = self?.parent.onTap else { return false }
                onTap()
                return true
            }

            var actions = HTMLTextRenderer.links(in: attributedText).map { link in
                let format = NSLocalizedString("accessibility.openLink", comment: "Open the named link")
                return UIAccessibilityCustomAction(name: String(format: format, link.title)) { [weak self] _ in
                    self?.route(url: link.url)
                    return true
                }
            }
            if opensPost {
                let name = NSLocalizedString("accessibility.openPost", comment: "Open the post")
                actions.append(UIAccessibilityCustomAction(name: name) { [weak self] _ in
                    self?.parent.onTap?()
                    return true
                })
            }
            label.accessibilityCustomActions = actions
        }

        func updateMeasuredHeight(_ measuredHeight: CGFloat) {
            let scheduledGeneration = renderGeneration
            DispatchQueue.main.async { [weak self] in
                guard let self,
                      HTMLHeightUpdatePolicy.shouldApply(
                          currentGeneration: self.renderGeneration,
                          scheduledGeneration: scheduledGeneration,
                          currentHeight: Double(self.parent.height),
                          measuredHeight: Double(measuredHeight)
                      )
                else {
                    return
                }
                self.parent.height = measuredHeight
            }
        }

        @objc
        func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let label else { return }
            if let linkURL = linkTarget(at: recognizer.location(in: label)) {
                route(url: linkURL)
            } else {
                parent.onTap?()
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard gestureRecognizer is UITapGestureRecognizer,
                  let label
            else {
                return true
            }
            return parent.onTap != nil || linkTarget(at: touch.location(in: label)) != nil
        }

        func contextMenuInteraction(
            _: UIContextMenuInteraction,
            configurationForMenuAtLocation location: CGPoint
        ) -> UIContextMenuConfiguration? {
            if let linkURL = linkTarget(at: location) {
                pendingCommitTarget = .link(linkURL)
                return makeLinkContextMenuConfiguration(url: linkURL)
            }

            guard let postId = parent.sneakPeekPostId else {
                pendingCommitTarget = nil
                return nil
            }

            pendingCommitTarget = .post(postId)
            return makePostContextMenuConfiguration(postId: postId)
        }

        func contextMenuInteraction(
            _: UIContextMenuInteraction,
            willPerformPreviewActionForMenuWith _: UIContextMenuConfiguration,
            animator: UIContextMenuInteractionCommitAnimating
        ) {
            guard let target = pendingCommitTarget else { return }
            animator.addCompletion { [weak self] in
                self?.commit(target: target)
            }
        }

        func linkTarget(at location: CGPoint) -> URL? {
            guard let label,
                  let attributedText = label.attributedText,
                  attributedText.length > 0,
                  label.bounds.width > 0
            else { return nil }

            let textRect = label.textRect(
                forBounds: label.bounds,
                limitedToNumberOfLines: label.numberOfLines
            )
            guard textRect.insetBy(dx: -8, dy: -8).contains(location) else { return nil }

            let textStorage = NSTextStorage(attributedString: attributedText)
            let layoutManager = NSLayoutManager()
            let textContainer = NSTextContainer(size: textRect.size)
            textContainer.lineFragmentPadding = 0
            textContainer.maximumNumberOfLines = label.numberOfLines
            textContainer.lineBreakMode = label.lineBreakMode
            layoutManager.addTextContainer(textContainer)
            textStorage.addLayoutManager(layoutManager)
            layoutManager.ensureLayout(for: textContainer)

            let containerPoint = CGPoint(
                x: location.x - textRect.minX,
                y: location.y - textRect.minY
            )
            let characterIndex = layoutManager.characterIndex(
                for: containerPoint,
                in: textContainer,
                fractionOfDistanceBetweenInsertionPoints: nil
            )

            guard characterIndex < textStorage.length else { return nil }

            var effectiveRange = NSRange(location: 0, length: 0)
            let value = textStorage.attribute(
                .link,
                at: characterIndex,
                effectiveRange: &effectiveRange
            )

            guard value != nil else { return nil }

            let glyphRange = layoutManager.glyphRange(forCharacterRange: effectiveRange, actualCharacterRange: nil)
            let linkRect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
            guard linkRect.insetBy(dx: -8, dy: -8).contains(containerPoint) else { return nil }

            let candidate: URL?
            if let url = value as? URL {
                candidate = url
            } else if let raw = value as? String {
                candidate = URL(string: raw)
            } else {
                candidate = nil
            }
            guard let candidate, HTMLContentLink.isOpenable(candidate) else {
                return nil
            }
            return candidate
        }

        private func makePostContextMenuConfiguration(postId: String) -> UIContextMenuConfiguration {
            UIContextMenuConfiguration(
                identifier: nil,
                previewProvider: { [weak self] in
                    self?.makePostPreviewController(postId: postId)
                },
                actionProvider: { [weak self] _ in
                    guard let self else { return UIMenu(children: []) }
                    return self.makePostContextMenu()
                }
            )
        }

        private func makePostContextMenu() -> UIMenu {
            var children: [UIMenuElement] = []

            if let shareURL = parent.sneakPeekShareURL {
                children.append(
                    UIAction(
                        title: NSLocalizedString("sneakpeek.action.sharePost", comment: "Share post"),
                        image: UIImage(systemName: "square.and.arrow.up")
                    ) { [weak self] _ in
                        self?.presentShareSheet(items: [shareURL])
                    }
                )
            }

            if let userMenu = makeUserActionMenu() {
                children.append(userMenu)
            }

            return UIMenu(children: children)
        }

        private func makeUserActionMenu() -> UIMenu? {
            guard let handle = parent.sneakPeekActorHandle else { return nil }

            var userChildren: [UIMenuElement] = []

            if parent.authManager?.isAuthenticated == true {
                userChildren.append(
                    UIDeferredMenuElement { [weak self] completion in
                        guard let self else {
                            completion([])
                            return
                        }
                        Task {
                            completion(await self.relationshipMenu.actions(handle: handle))
                        }
                    }
                )
            }

            if let profileURL = actorProfileURL(handle: handle) {
                userChildren.append(
                    UIAction(
                        title: NSLocalizedString("sneakpeek.action.shareProfileLink", comment: "Share profile link"),
                        image: UIImage(systemName: "link")
                    ) { [weak self] _ in
                        self?.presentShareSheet(items: [profileURL])
                    }
                )
            }

            guard !userChildren.isEmpty else { return nil }

            return UIMenu(
                title: NSLocalizedString("sneakpeek.menu.user", comment: "User menu"),
                image: UIImage(systemName: "person.crop.circle"),
                children: userChildren
            )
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
                    ) { _ in
                        self.presentShareSheet(items: [url])
                    }
                    return UIMenu(children: [openAction, shareAction])
                }
            )
        }

        private func makePostPreviewController(postId: String) -> UIViewController {
            let preview = PostDetailView(postId: postId)
                .frame(
                    width: SneakPeekPreviewLayout.width(inContainerOfWidth: label?.window?.bounds.width),
                    height: SneakPeekPreviewLayout.height
                )
                .ignoresSafeArea()
                .environmentObject(FontSettingsManager.shared)

            var finalPreview = AnyView(preview)
            if let authManager = parent.authManager {
                finalPreview = AnyView(finalPreview.environment(authManager))
            }
            if let navigationCoordinator = parent.navigationCoordinator {
                finalPreview = AnyView(finalPreview.environment(navigationCoordinator))
            }
            if let externalURLRouter = parent.externalURLRouter {
                finalPreview = AnyView(finalPreview.environment(externalURLRouter))
            }

            finalPreview = AnyView(finalPreview.environment(\.inAppLinkOpener, inAppLinkOpener))

            let controller = UIHostingController(rootView: finalPreview)
            controller.view.backgroundColor = .systemBackground
            controller.view.insetsLayoutMarginsFromSafeArea = false
            controller.view.directionalLayoutMargins = .zero
            return controller
        }

        private func commit(target: CommitTarget) {
            switch target {
            case let .post(postId):
                parent.navigationCoordinator?.navigateToPost(id: postId)
            case let .link(url):
                route(url: url)
            }
        }

        func route(url: URL) {
            HTMLContentLink(
                inAppLinkOpener: inAppLinkOpener,
                authManager: parent.authManager,
                navigationCoordinator: parent.navigationCoordinator,
                externalURLRouter: parent.externalURLRouter
            ).open(url)
        }

        private func presentShareSheet(items: [Any]) {
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let error = await ShareSheetPresentationCaller.shared.present(items: items, from: label) {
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

final class SelfSizingHTMLLabel: UILabel {
    /// Identifies the text for the shared height cache.
    var contentKey: String?
    var onAccessibilityActivate: (() -> Bool)?
    private var lastKnownWidth: CGFloat = 0
    private var lastReportedHeight: CGFloat = 0
    var onHeightChange: ((CGFloat) -> Void)?

    override var attributedText: NSAttributedString? {
        didSet {
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }

    override var text: String? {
        didSet {
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }

    override var font: UIFont! {
        didSet {
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }

    func measuredHeight(for width: CGFloat) -> CGFloat {
        guard width > 0 else { return 0 }
        preferredMaxLayoutWidth = width
        guard let contentKey else { return computeHeight(for: width) }

        // The label also resizes its fonts by itself when the text size changes.
        let key = "\(contentKey)|\(traitCollection.preferredContentSizeCategory.rawValue)"
        if let cached = HTMLAttributedStringCache.shared.height(for: key, width: width) {
            return cached
        }
        let height = computeHeight(for: width)
        HTMLAttributedStringCache.shared.setHeight(height, for: key, width: width)
        return height
    }

    override func accessibilityActivate() -> Bool {
        onAccessibilityActivate?() ?? super.accessibilityActivate()
    }

    private func computeHeight(for width: CGFloat) -> CGFloat {

        let fittingHeight = sizeThatFits(
            CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        ).height

        let textKitHeight = measuredTextKitHeight(for: width)
        let boundingHeight = attributedText?.boundingRect(
            with: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        ).height ?? 0

        return ceil(max(fittingHeight, textKitHeight, boundingHeight)) + 4
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.width != lastKnownWidth else { return }
        lastKnownWidth = bounds.width
        preferredMaxLayoutWidth = bounds.width
        invalidateIntrinsicContentSize()
        reportHeightIfNeeded()
    }

    override var intrinsicContentSize: CGSize {
        guard let targetWidth = [bounds.width, window?.bounds.width ?? 0].first(where: { $0 > 0 }) else {
            return CGSize(width: UIView.noIntrinsicMetric, height: UIView.noIntrinsicMetric)
        }
        return CGSize(width: UIView.noIntrinsicMetric, height: measuredHeight(for: targetWidth))
    }

    func reportHeightIfNeeded() {
        let targetWidth = bounds.width > 0 ? bounds.width : 0
        guard targetWidth > 0 else { return }
        let fittedHeight = measuredHeight(for: targetWidth)
        guard fittedHeight > 0, abs(fittedHeight - lastReportedHeight) > 0.5 else { return }
        lastReportedHeight = fittedHeight
        onHeightChange?(fittedHeight)
    }

    private func measuredTextKitHeight(for width: CGFloat) -> CGFloat {
        guard let attributedText, attributedText.length > 0 else { return 0 }

        let textStorage = NSTextStorage(attributedString: attributedText)
        let layoutManager = NSLayoutManager()
        let textContainer = NSTextContainer(size: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude))
        textContainer.lineFragmentPadding = 0
        textContainer.maximumNumberOfLines = numberOfLines
        textContainer.lineBreakMode = lineBreakMode
        layoutManager.addTextContainer(textContainer)
        textStorage.addLayoutManager(layoutManager)
        layoutManager.ensureLayout(for: textContainer)
        return layoutManager.usedRect(for: textContainer).height
    }
}
