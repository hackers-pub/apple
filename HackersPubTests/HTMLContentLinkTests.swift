import Foundation
@testable import HackersPub
import SwiftUI
import Testing
import UIKit

@MainActor
private final class LinkOpenerStub: InAppLinkOpening {
    private(set) var opened: [URL] = []

    func open(_ url: URL) async -> InAppLinkResult {
        opened.append(url)
        return .openedInApp
    }
}

@MainActor
struct HTMLContentLinkTests {
    private func drain() async {
        for _ in 0 ..< 20 { await Task.yield() }
    }

    @Test
    func theSceneOpenerHandlesLinksWhenPresent() async throws {
        let opener = LinkOpenerStub()
        let systemOpener = HTMLTestRecordingSystemURLOpener()
        let router = systemOpener.makeRouter()
        let url = try #require(URL(string: "https://hackers.pub/@ann"))

        HTMLContentLink(
            inAppLinkOpener: opener,
            navigationCoordinator: NavigationCoordinator(),
            externalURLRouter: router
        ).open(url)
        await drain()

        #expect(opener.opened == [url])
        #expect(router.destination == nil)
        #expect(systemOpener.openedURLs.isEmpty)
    }

    @Test(arguments: [
        "https://hackers.pub/sign/in/0f1e2d3c?code=ABC",
        "https://www.hackers.pub/Sign/In/0f1e2d3c?code=ABC",
        "http://hackers.pub/applink/sign/in/0f1e2d3c?code=ABC",
        "https://hackers.pub/verify?token=t&code=c",
        "hackerspub://verify?token=t&code=c",
        "javascript:alert(1)"
    ])
    func contentNeverOpensSignInLinksOrUnsafeSchemes(_ rawURL: String) async throws {
        let opener = LinkOpenerStub()
        let systemOpener = HTMLTestRecordingSystemURLOpener()
        let router = systemOpener.makeRouter()
        let url = try #require(URL(string: rawURL))

        HTMLContentLink(inAppLinkOpener: opener, externalURLRouter: router).open(url)
        HTMLContentLink(externalURLRouter: router).open(url)
        HTMLContentLink(navigationCoordinator: NavigationCoordinator(), externalURLRouter: router).open(url)
        await drain()

        #expect(opener.opened.isEmpty)
        #expect(router.destination == nil)
        #expect(systemOpener.openedURLs.isEmpty)
    }

    @Test
    func everyRendererUsesTheSceneOpener() async throws {
        let opener = LinkOpenerStub()
        let height = Binding.constant(CGFloat(0))
        let url = try #require(URL(string: "https://example.com/post"))

        let interactive = InteractiveHTMLTextView(html: "", height: height).makeCoordinator()
        interactive.inAppLinkOpener = opener
        interactive.route(url: url)
        let selectable = SelectableHTMLTextView(html: "", height: height).makeCoordinator()
        selectable.inAppLinkOpener = opener
        selectable.route(url: url)
        let web = HTMLWebView(html: "", height: height).makeCoordinator()
        web.inAppLinkOpener = opener
        web.route(url: url)
        let markdown = MarkdownPreviewView(html: "", isLoading: .constant(false)).makeCoordinator()
        markdown.inAppLinkOpener = opener
        markdown.route(url: url)
        await drain()

        #expect(opener.opened == [url, url, url, url])
    }

    // MARK: - Menus and previews

    nonisolated static let signInLinks = [
        "https://hackers.pub/sign/in/0f1e2d3c?code=ABC", "https://hackers.pub/verify?token=t&code=c"
    ]

    @Test(arguments: signInLinks)
    func signInLinksInFeedTextHaveNoTapMenuOrPreview(_ rawURL: String) throws {
        let coordinator = InteractiveHTMLTextView(html: "", height: .constant(0)).makeCoordinator()
        let label = SelfSizingHTMLLabel()
        label.frame = CGRect(x: 0, y: 0, width: 320, height: 60)
        label.numberOfLines = 0
        coordinator.label = label
        let interaction = UIContextMenuInteraction(delegate: coordinator)
        func menu(for address: String) throws -> UIContextMenuConfiguration? {
            label.attributedText = NSAttributedString(
                string: "Click here",
                attributes: [.font: UIFont.systemFont(ofSize: 17), .link: try #require(URL(string: address))]
            )
            label.layoutIfNeeded()
            return coordinator.contextMenuInteraction(
                interaction,
                configurationForMenuAtLocation: CGPoint(x: 20, y: 12)
            )
        }

        #expect(try menu(for: "https://example.com/post") != nil)
        #expect(try menu(for: rawURL) == nil)
        #expect(coordinator.linkTarget(at: CGPoint(x: 20, y: 12)) == nil)
    }

    @Test(arguments: signInLinks)
    func signInLinksAreNotLinksInRenderedText(_ rawURL: String) throws {
        let source = NSAttributedString(string: "sign in", attributes: [.link: try #require(URL(string: rawURL))])
        #expect(HTMLTextRenderer.links(in: source).isEmpty, "VoiceOver gets no action")

        let rendered = HTMLTextRenderer.styledAttributedString(from: source, uiFont: .systemFont(ofSize: 17), uiColor: .label)
        #expect(rendered.attribute(.link, at: 0, effectiveRange: nil) == nil)
    }

    @Test(arguments: signInLinks)
    func signInLinksInWebViewsHaveNoPreview(_ rawURL: String) throws {
        let url = try #require(URL(string: rawURL))
        let allowed = try #require(URL(string: "https://example.com/post"))
        let web = HTMLWebView(html: "", height: .constant(0)).makeCoordinator()
        #expect(web.normalizedURL(from: allowed.absoluteString) == allowed)
        #expect(web.normalizedURL(from: rawURL) == nil)

        let markdown = MarkdownPreviewView(html: "", isLoading: .constant(false)).makeCoordinator()
        #expect(markdown.contextMenuConfiguration(forLink: allowed) != nil)
        #expect(markdown.contextMenuConfiguration(forLink: url) == nil)
        #expect(markdown.contextMenuConfiguration(forLink: nil) == nil)
    }

    // MARK: - VoiceOver

    @Test
    func voiceOverGetsAnActionForEachLinkAndForThePost() async throws {
        let opener = LinkOpenerStub()
        var taps = 0
        let html = "<p><a href=\"https://example.com/a\">First <b>link</b></a> and "
            + "<a href=\"https://example.com/b\">second</a>, <a href=\"https://example.com/a\">First <b>link</b></a>, "
            + "<a href=\"javascript:x()\">unsafe</a></p>"
        let view = InteractiveHTMLTextView(html: html, height: .constant(0), onTap: { taps += 1 })
        let coordinator = view.makeCoordinator()
        coordinator.inAppLinkOpener = opener
        let label = SelfSizingHTMLLabel()
        coordinator.label = label
        coordinator.render(
            cacheKey: UUID().uuidString,
            html: html,
            uiFont: .systemFont(ofSize: 17),
            uiColor: .label
        )
        try await waitForRenderer { coordinator.hasRendered }

        #expect(label.isAccessibilityElement)
        #expect(label.accessibilityTraits.contains(.button))
        #expect(label.accessibilityLabel == "First link and second, First link, unsafe")
        let format = NSLocalizedString("accessibility.openLink", comment: "")
        let actions = try #require(label.accessibilityCustomActions)
        #expect(actions.map(\.name) == [
            String(format: format, "First link"),
            String(format: format, "second"),
            NSLocalizedString("accessibility.openPost", comment: "")
        ])

        for action in actions {
            let handler = try #require(action.actionHandler)
            #expect(handler(action))
        }
        await drain()
        #expect(opener.opened.map(\.absoluteString) == ["https://example.com/a", "https://example.com/b"])
        #expect(taps == 1)

        #expect(label.accessibilityActivate())
        #expect(taps == 2)
    }

    @Test
    func textWithoutAPostToOpenIsNotAButton() async throws {
        let view = InteractiveHTMLTextView(html: "plain", height: .constant(0))
        let coordinator = view.makeCoordinator()
        let label = SelfSizingHTMLLabel()
        coordinator.label = label
        coordinator.render(cacheKey: UUID().uuidString, html: "plain", uiFont: .systemFont(ofSize: 17), uiColor: .label)
        try await waitForRenderer { coordinator.hasRendered }

        #expect(label.accessibilityTraits == .staticText)
        #expect(label.accessibilityCustomActions?.isEmpty == true)
        #expect(!label.accessibilityActivate())
    }
}
