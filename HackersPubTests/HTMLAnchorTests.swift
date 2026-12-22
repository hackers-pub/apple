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
    func contentsEntriesScrollToTheirHeadings() async throws {
        let html = (0 ..< 12).map { index in
            "<h2 id=\"s\(index)\">Heading \(index)</h2>" + String(repeating: "<p>Text</p>", count: 30)
        }.joined()
        let toc = (0 ..< 12).map { ArticleTOCItem(id: "s\($0)", title: "Heading \($0)", level: 1, children: []) }
        var proxy: ScrollViewProxy?
        let host = RendererViewHost(
            rendererEnvironment(
                ScrollViewReader { reader in
                    ScrollView {
                        ArticleContentPane(html: html, toc: toc, media: [], onAnchorSelected: { _ in })
                    }
                    .onAppear { proxy = reader }
                },
                navigationCoordinator: NavigationCoordinator(),
                externalURLRouter: ExternalURLRouter()
            )
        )
        defer { host.close() }
        let webView = try await host.firstSubview(ofType: WKWebView.self)
        try await waitForRenderer(attempts: 500) { webView.bounds.height > 2000 }
        try await Task.sleep(for: .milliseconds(200))
        host.layout()

        for id in ["s7", "s2"] {
            let top = try #require(
                try await webView.evaluateJavaScript("document.getElementById('\(id)').getBoundingClientRect().top")
                    as? Double
            )
            try #require(proxy).scrollTo(id, anchor: .top)
            let scrollView = try #require(enclosingScrollView(of: webView))
            let expected = webView.convert(CGPoint(x: 0, y: top), to: scrollView).y
            try await waitForRenderer {
                host.layout()
                return abs(scrollView.contentOffset.y + scrollView.adjustedContentInset.top - expected) < 2
            }
        }
    }

    @Test
    func footnoteLinksScrollTheSurroundingScrollView() async throws {
        let html = "<p><a href=\"#fn1\" id=\"ref\">1</a></p>" + String(repeating: "<p>Text</p>", count: 120)
            + "<ol><li id=\"fn1\">Note</li></ol>" + String(repeating: "<p>Text</p>", count: 60)
        let host = RendererViewHost(
            rendererEnvironment(
                ScrollView { PostContentDetailView(html: html, media: []) },
                navigationCoordinator: NavigationCoordinator(),
                externalURLRouter: ExternalURLRouter()
            )
        )
        defer { host.close() }
        let webView = try await host.firstSubview(ofType: WKWebView.self)
        try await waitForRenderer(attempts: 500) { webView.bounds.height > 2000 }
        let scrollView = try #require(enclosingScrollView(of: webView))
        let start = scrollView.contentOffset.y

        _ = try await webView.evaluateJavaScript("document.getElementById('ref').click()")

        try await waitForRenderer(attempts: 500) { scrollView.contentOffset.y > start + 1000 }
        let text = try await webView.evaluateJavaScript("document.getElementById('fn1').textContent") as? String
        #expect(text == "Note")
    }

    private func enclosingScrollView(of webView: WKWebView) -> UIScrollView? {
        sequence(first: webView as UIView, next: \.superview).dropFirst().lazy.compactMap { $0 as? UIScrollView }.first
    }
}
