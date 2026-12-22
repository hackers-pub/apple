@testable import HackersPub
import SwiftUI
import Testing
import UIKit
import WebKit

@MainActor
struct HTMLCustomEmojiTests {
    /// The markup the server writes for a custom emoji.
    private let emoji = "<img src=\"https://e.example/parrot.png\" alt=\":parrot:\" style=\"\n  height: 1em;\n\" />"

    @Test(arguments: [
        (":parrot:", true), (":party_parrot-2:", true), (":a:", true),
        ("::", false), (":", false), ("parrot", false), (":two words:", false), (":a:b:", false), (":사람:", false)
    ])
    func shortcodes(text: String, expected: Bool) {
        #expect(HTMLCustomEmoji.isShortcode(text) == expected)
    }

    @Test
    func truncationKeepsEmojiAsOneCharacterAndDropsOtherImages() {
        let photo = "<img src=\"https://e.example/photo.jpg\" alt=\"A photo\">"

        #expect("<p>\(emoji)</p>".htmlTruncatedContent(maxLength: 10).html == "<p>\(emoji)</p>")
        #expect("<p>a\(photo)b</p>".htmlTruncatedContent(maxLength: 10).html == "<p>ab</p>")
        #expect("<p>a\(emoji)bc</p>".htmlTruncatedContent(maxLength: 2).html == "<p>a\(emoji)…</p>")
        #expect("<p>ab\(emoji)</p>".htmlTruncatedContent(maxLength: 2).html == "<p>ab…</p>")
    }

    @Test
    func emojiOnlyPostIsNotBlankInAFeed() async throws {
        let truncated = "<p>\(emoji)</p>".htmlTruncatedContent(maxLength: 500).html
        let rendered = try await HTMLTextRenderer.attributedString(
            cacheKey: UUID().uuidString,
            html: truncated,
            uiFont: .systemFont(ofSize: 17),
            uiColor: .label
        )

        #expect(rendered.string == ":parrot:")
        #expect(HTMLVisibleTextFallback.text(from: truncated) == ":parrot:")
    }

    @Test
    func displayNamesReadAsPlainText() async throws {
        let name = "O&#39;Brien \(emoji)"

        #expect(HTMLVisibleTextFallback.text(from: name) == "O'Brien :parrot:")
        #expect(ActorNameFormatter.plain(name: name, rawName: nil, handle: "@ann") == "O'Brien :parrot:")
        let rendered = try await HTMLTextRenderer.attributedString(
            cacheKey: UUID().uuidString,
            html: name,
            uiFont: .systemFont(ofSize: 17),
            uiColor: .label
        )
        #expect(rendered.string == "O'Brien :parrot:")
    }

    @Test(arguments: ["&#39;", "&#x27;", "&apos;"])
    func everyRendererDecodesTheSameReferences(_ reference: String) {
        #expect(HTMLVisibleTextFallback.text(from: "a\(reference)b") == "a'b")
        #expect(HTMLTokenizer.tokenize(reference) == [.entity(raw: reference, decoded: "'")])
        #expect(ActorNameFormatter.plain(name: "a\(reference)b", rawName: nil, handle: "@ann") == "a'b")
    }

    @Test
    func emojiIsAsTallAsTheTextInPostDetail() async throws {
        var height: CGFloat = 0
        let host = RendererViewHost(
            HTMLWebView(
                html: "<p>a \(emoji) b</p><img src=\"https://e.example/x.png\" alt=\"photo\" class=\"custom-emoji\">",
                height: Binding(get: { height }, set: { height = $0 })
            )
        )
        defer { host.close() }
        let webView = try await host.firstSubview(ofType: WKWebView.self)
        try await waitForRenderer(attempts: 500) { height > 0 }

        let ratio = try await webView.evaluateJavaScript("""
        parseFloat(getComputedStyle(document.querySelector('img')).height)
            / parseFloat(getComputedStyle(document.querySelector('p')).fontSize)
        """) as? Double
        let measured = try #require(ratio)
        #expect(abs(measured - 1) < 0.01)
        // Remote markup cannot give itself the app's class.
        let count = try await webView.evaluateJavaScript("document.querySelectorAll('.custom-emoji').length") as? Int
        #expect(count == 1)
    }
}
