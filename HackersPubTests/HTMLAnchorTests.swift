import Foundation
@testable import HackersPub
import SwiftUI
import Testing
import UIKit
import WebKit

@MainActor
struct HTMLAnchorTests {
    @Test
    func ladderPutsEachHeadingAtItsMeasuredTop() {
        let layout = HTMLAnchorLadder.layout([
            HTMLWebAnchor(id: "b", top: 120),
            HTMLWebAnchor(id: "a", top: 40),
            HTMLWebAnchor(id: "b", top: 300),
            HTMLWebAnchor(id: "bad", top: .nan)
        ])

        #expect(layout.leadingHeight == 40)
        #expect(layout.steps == [
            HTMLAnchorLadder.Step(id: "a", height: 80),
            HTMLAnchorLadder.Step(id: "b", height: 1)
        ])
        #expect(HTMLAnchorLadder.layout([]).steps.isEmpty)
    }

    @Test
    func voiceOverReachesContentsEntriesAsButtons() async throws {
        var selected: [String] = []
        let host = RendererViewHost(
            ArticleTOCPanel(items: [ArticleTOCItem(id: "s1", title: "First heading", level: 1)]) {
                selected.append($0)
            }
        )
        defer { host.close() }
        let window = try #require(try await host.firstSubview(ofType: UIView.self).window)

        // SwiftUI builds accessibility elements only while an assistive client is active.
        let automation = try AccessibilityAutomation()
        defer { automation.restore() }
        try await waitForRenderer { accessibilityElement(labeled: "First heading", in: window) != nil }
        let entry = try #require(accessibilityElement(labeled: "First heading", in: window))
        #expect(entry.accessibilityTraits.contains(.button))
        #expect(entry.accessibilityActivate())
        #expect(selected == ["s1"])
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func contentsFootnotesAndBackLinksLandOnTheirTargets(_ direction: LayoutDirection) async throws {
        let article = try await ArticlePage(direction: direction)
        defer { article.host.close() }

        for index in [7, 2, 11] {
            try await article.pressContentsEntry(index)
            try await article.expectTop(of: "s\(index)")
        }
        // Down to the note and back up to where it was cited.
        try await article.follow(linkID: "ref")
        try await article.expectTop(of: "fn1")
        try await article.follow(linkID: "back")
        try await article.expectTop(of: "ref")
    }

    @Test
    func contentsEntryPressedWhileTheArticleLoadsStillLands() async throws {
        let article = try await ArticlePage(direction: .leftToRight, pressedWhileLoading: 7)
        defer { article.host.close() }
        try await article.expectTop(of: "s7")
    }
}

@MainActor
private func accessibilityElement(labeled label: String, in root: NSObject, depth: Int = 0) -> NSObject? {
    if root.isAccessibilityElement, root.accessibilityLabel == label { return root }
    guard depth < 40 else { return nil }
    let elements = (root.accessibilityElements ?? []).compactMap { $0 as? NSObject }
    let children = elements + ((root as? UIView)?.subviews ?? [])
    return children.lazy.compactMap { accessibilityElement(labeled: label, in: $0, depth: depth + 1) }.first
}

/// Tells the test process that an assistive client is active, as UI tests do.
@MainActor
private struct AccessibilityAutomation {
    private typealias Getter = @convention(c) () -> Int32
    private typealias Setter = @convention(c) (Int32) -> Void

    private let previous: Int32
    private let set: Setter

    init() throws {
        let library = try #require(dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW))
        let getter = try #require(dlsym(library, "_AXSAutomationEnabled"))
        let setter = try #require(dlsym(library, "_AXSSetAutomationEnabled"))
        previous = unsafeBitCast(getter, to: Getter.self)()
        set = unsafeBitCast(setter, to: Setter.self)
        set(1)
    }

    func restore() {
        set(previous)
    }
}

/// A long article in a scroll view, wired as on the detail screen.
@MainActor
private struct ArticlePage {
    let host: RendererViewHost
    private let webView: WKWebView
    private let scrollView: UIScrollView
    private let toc: [ArticleTOCItem]

    init(direction: LayoutDirection, pressedWhileLoading early: Int? = nil) async throws {
        let isRightToLeft = direction == .rightToLeft
        let heading = isRightToLeft ? "כותרת" : "Heading"
        let text = isRightToLeft ? "טקסט של המאמר" : "Text of the article"
        // New text each time: the height of a known page is used before the page has loaded.
        let html = "<p>\(UUID().uuidString) \(text)<a href=\"#fn1\" id=\"ref\">1</a></p>"
            + (0 ..< 14).map { index in
                "<h2 id=\"s\(index)\">\(heading) \(index)</h2>" + String(repeating: "<p>\(text)</p>", count: 30)
            }.joined()
            + "<ol><li id=\"fn1\">\(text) <a href=\"#ref\" id=\"back\">↩</a></li></ol>"
            + String(repeating: "<p>\(text)</p>", count: 60)
        let toc = (0 ..< 14).map {
            ArticleTOCItem(id: "s\($0)", title: "\(heading) \($0)", level: 1)
        }
        let host = RendererViewHost(
            rendererEnvironment(
                ScrollViewReader { proxy in
                    ScrollView {
                        ArticleContentPane(html: html, toc: toc, media: []) { id in
                            proxy.scrollTo(id, anchor: .top)
                        }
                    }
                }
                .environment(\.layoutDirection, direction),
                navigationCoordinator: NavigationCoordinator(),
                externalURLRouter: ExternalURLRouter()
            )
        )
        let webView = try await host.firstSubview(ofType: WKWebView.self)
        if let early {
            try await Self.press(toc[early], in: host)
            #expect(webView.bounds.height < 5000, "The article had already loaded")
        }
        try await waitForRenderer(attempts: 500) { webView.bounds.height > 5000 }
        try await Task.sleep(for: .milliseconds(200))
        host.layout()

        self.host = host
        self.toc = toc
        self.webView = webView
        scrollView = try #require(
            sequence(first: webView as UIView, next: \.superview).dropFirst().lazy.compactMap { $0 as? UIScrollView }.first
        )
    }

    func pressContentsEntry(_ index: Int) async throws {
        try await Self.press(toc[index], in: host)
    }

    private static func press(_ entry: ArticleTOCItem, in host: RendererViewHost) async throws {
        let window = try #require(try await host.firstSubview(ofType: UIView.self).window)
        let automation = try AccessibilityAutomation()
        defer { automation.restore() }
        try await waitForRenderer { accessibilityElement(labeled: entry.title, in: window) != nil }
        #expect(try #require(accessibilityElement(labeled: entry.title, in: window)).accessibilityActivate())
    }

    func follow(linkID: String) async throws {
        _ = try await webView.evaluateJavaScript("document.getElementById('\(linkID)').click()")
    }

    func expectTop(of elementID: String) async throws {
        let top = try #require(
            try await webView.evaluateJavaScript("document.getElementById('\(elementID)').getBoundingClientRect().top")
                as? Double
        )
        let expected = webView.convert(CGPoint(x: 0, y: top), to: scrollView).y
        do {
            try await waitForRenderer(attempts: 400) {
                host.layout()
                return abs(scrollView.contentOffset.y + scrollView.adjustedContentInset.top - expected) < 2
            }
        } catch {
            Issue.record("\(elementID): offset \(scrollView.contentOffset.y), expected top \(expected)")
        }
    }
}
