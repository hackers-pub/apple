@testable import HackersPub
import SwiftUI
import Testing
import UIKit
import WebKit

@MainActor
struct HTMLTextDirectionTests {
    @Test(arguments: [
        ("שלום world", true), ("مرحبا", true), ("123 — שלום", true), ("\u{200F}1", true),
        ("hello שלום", false), ("안녕 שלום", false), ("123", false), ("", false)
    ])
    func firstStrongLetterDecides(text: String, expected: Bool) {
        #expect(HTMLTextDirection.isRightToLeft(text) == expected)
    }

    @Test
    func textViewsLayOutEachParagraphInItsOwnDirection() async throws {
        let rendered = try await HTMLTextRenderer.attributedString(
            cacheKey: UUID().uuidString,
            html: "<p>English</p><p>שלום <b>עולם</b></p><p dir=\"rtl\">123</p>",
            uiFont: .systemFont(ofSize: 17),
            uiColor: .label
        )
        func style(at text: String) throws -> NSParagraphStyle {
            let range = (rendered.string as NSString).range(of: text)
            try #require(range.location != NSNotFound)
            return try #require(
                rendered.attribute(.paragraphStyle, at: range.location, effectiveRange: nil) as? NSParagraphStyle
            )
        }

        #expect(try style(at: "English").baseWritingDirection != .rightToLeft)
        #expect(try style(at: "שלום").baseWritingDirection == .rightToLeft)
        #expect(try style(at: "עולם").baseWritingDirection == .rightToLeft)
        #expect(try style(at: "שלום").alignment != .left)
        #expect(try style(at: "123").baseWritingDirection == .rightToLeft)
    }

    @Test
    func webViewsLayOutEachParagraphInItsOwnDirection() async throws {
        var height: CGFloat = 0
        let host = RendererViewHost(
            HTMLWebView(
                html: "<p>hello</p><p>שלום</p><p dir=\"rtl\">hello</p><p dir=\"ltr\">שלום</p>",
                height: Binding(get: { height }, set: { height = $0 })
            )
        )
        defer { host.close() }
        let webView = try await host.firstSubview(ofType: WKWebView.self)
        try await waitForRenderer(attempts: 500) { height > 0 }

        let sides = try await webView.evaluateJavaScript("""
        Array.from(document.querySelectorAll('p')).map(function(paragraph) {
            var range = document.createRange();
            range.selectNodeContents(paragraph);
            return range.getBoundingClientRect().left < window.innerWidth / 2 ? 'left' : 'right';
        }).join()
        """) as? String
        #expect(sides == "left,right,right,left")
    }
}
