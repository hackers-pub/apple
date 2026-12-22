@testable import HackersPub
import SwiftUI
import Testing
import UIKit

@MainActor
struct HTMLTextInteractionPolicyTests {
    @Test(arguments: [
        (HTMLContentRenderingContext.feedPreview, false),
        (HTMLContentRenderingContext.embeddedPreview, false),
        (HTMLContentRenderingContext.detail, true),
        (HTMLContentRenderingContext.document, true),
        (HTMLContentRenderingContext.profileBio, true)
    ])
    func selectionPolicyKeepsFeedLongPressSeparateFromDetailSelection(
        _ context: HTMLContentRenderingContext,
        _ expected: Bool
    ) {
        #expect(HTMLTextInteractionPolicy.allowsSelection(in: context) == expected)
    }

    @Test
    func selectableTextConfigurationIsNoneditableAndNonscrolling() {
        let textView = UITextView()
        HTMLTextInteractionPolicy.configure(textView, allowsSelection: true)

        #expect(!textView.isEditable)
        #expect(textView.isSelectable)
        #expect(!textView.isScrollEnabled)
        #expect(!textView.alwaysBounceVertical)
    }

    @Test
    func selectableCoordinatorRoutesOnlyTheDefaultLinkAction() throws {
        let preference = HTMLTestInAppBrowserPreference()
        defer { preference.restore() }
        let systemOpener = HTMLTestRecordingSystemURLOpener()
        let router = systemOpener.makeRouter()
        router.useInAppBrowser = true
        var measuredHeight: CGFloat = 0
        let parent = SelectableHTMLTextView(
            html: "<a href=\"https://example.com/post\">post</a>",
            height: Binding(
                get: { measuredHeight },
                set: { measuredHeight = $0 }
            ),
            externalURLRouter: router
        )
        let coordinator = parent.makeCoordinator()
        let url = try #require(URL(string: "https://example.com/post"))

        #expect(coordinator.menuConfiguration(for: .link(url), defaultMenu: UIMenu()) != nil)
        #expect(router.destination == nil)

        var defaultActionCount = 0
        let defaultAction = UIAction { _ in defaultActionCount += 1 }
        let action = try #require(coordinator.primaryAction(for: .link(url), defaultAction: defaultAction))
        #expect(router.destination == nil)
        action.performWithSender(nil, target: nil)
        #expect(defaultActionCount == 0)
        #expect(router.destination?.url == url)
        #expect(systemOpener.openedURLs.isEmpty)
    }

    @Test(arguments: [
        "shortcuts://run-shortcut?name=pwn",
        "hackerspub://post/123",
        "javascript:alert(1)",
        "file:///etc/passwd",
        "https://hackers.pub/sign/in/0f1e2d3c?code=ABC",
        "https://hackers.pub/verify?token=t&code=c"
    ])
    func selectableCoordinatorRejectsDisallowedSchemesAcrossAllInteractions(_ rawURL: String) throws {
        let preference = HTMLTestInAppBrowserPreference()
        defer { preference.restore() }
        let systemOpener = HTMLTestRecordingSystemURLOpener()
        let router = systemOpener.makeRouter()
        router.useInAppBrowser = true
        var measuredHeight: CGFloat = 0
        let parent = SelectableHTMLTextView(
            html: "<p>link</p>",
            height: Binding(
                get: { measuredHeight },
                set: { measuredHeight = $0 }
            ),
            externalURLRouter: router
        )
        let coordinator = parent.makeCoordinator()
        let url = try #require(URL(string: rawURL))

        #expect(coordinator.primaryAction(for: .link(url), defaultAction: UIAction { _ in }) == nil)
        #expect(coordinator.menuConfiguration(for: .link(url), defaultMenu: UIMenu()) == nil)
        #expect(router.destination == nil)
        #expect(systemOpener.openedURLs.isEmpty)

        coordinator.route(url: url)
        #expect(router.destination == nil)
        #expect(systemOpener.openedURLs.isEmpty)
    }

    @Test
    func interactiveCoordinatorRejectsDisallowedLinkTargetsAndRouting() throws {
        let preference = HTMLTestInAppBrowserPreference()
        defer { preference.restore() }
        let systemOpener = HTMLTestRecordingSystemURLOpener()
        let router = systemOpener.makeRouter()
        router.useInAppBrowser = true
        var measuredHeight: CGFloat = 0
        let parent = InteractiveHTMLTextView(
            html: "<p>links</p>",
            height: Binding(
                get: { measuredHeight },
                set: { measuredHeight = $0 }
            ),
            externalURLRouter: router
        )
        let coordinator = parent.makeCoordinator()
        let label = SelfSizingHTMLLabel()
        label.frame = CGRect(x: 0, y: 0, width: 320, height: 60)
        label.numberOfLines = 0
        label.lineBreakMode = .byWordWrapping
        coordinator.label = label

        let disallowedURL = try #require(URL(string: "shortcuts://run-shortcut?name=pwn"))
        let disallowedText = NSMutableAttributedString(
            string: "Click here",
            attributes: [.font: UIFont.systemFont(ofSize: 17)]
        )
        disallowedText.addAttribute(.link, value: disallowedURL, range: NSRange(location: 0, length: 10))
        label.attributedText = disallowedText
        label.layoutIfNeeded()

        #expect(coordinator.linkTarget(at: CGPoint(x: 20, y: 12)) == nil)

        coordinator.route(url: disallowedURL)
        #expect(router.destination == nil)
        #expect(systemOpener.openedURLs.isEmpty)

        let allowedURL = try #require(URL(string: "https://example.com/post"))
        let allowedText = NSMutableAttributedString(
            string: "Click here",
            attributes: [.font: UIFont.systemFont(ofSize: 17)]
        )
        allowedText.addAttribute(.link, value: allowedURL, range: NSRange(location: 0, length: 10))
        label.attributedText = allowedText
        label.layoutIfNeeded()

        #expect(coordinator.linkTarget(at: CGPoint(x: 20, y: 12)) == allowedURL)
        coordinator.route(url: allowedURL)
        #expect(router.destination?.url == allowedURL)
        #expect(systemOpener.openedURLs.isEmpty)
    }
}
