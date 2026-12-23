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

    @Test
    func picturesAreFoundByShortcode() {
        let photo = "<img src=\"https://e.example/photo.jpg\" alt=\"A photo\">"
        let script = "<img src=\"javascript:alert(1)\" alt=\":bad:\">"

        #expect(HTMLCustomEmoji.sources(in: "Ann \(emoji)\(photo)\(script)")
            == [":parrot:": URL(string: "https://e.example/parrot.png")!])
        #expect(HTMLCustomEmoji.sources(in: ":parrot:").isEmpty)
        #expect(HTMLCustomEmoji.sources(in: nil).isEmpty)
    }

    @Test(arguments: [
        ("Ann :parrot:", [HTMLCustomEmoji.Piece.text("Ann "), .emoji(":parrot:")]),
        (":parrot::parrot:!", [.emoji(":parrot:"), .emoji(":parrot:"), .text("!")]),
        ("9:30 :other:parrot: 사람", [.text("9:30 :other"), .emoji(":parrot:"), .text(" 사람")]),
        ("a : b", [.text("a : b")]),
        ("", [])
    ])
    func textIsSplitAtKnownShortcodes(text: String, expected: [HTMLCustomEmoji.Piece]) {
        #expect(HTMLCustomEmoji.pieces(of: text, known: [":parrot:"]) == expected)
    }

    @Test(arguments: [Font.headline, .caption, .title])
    func pictureInANameKeepsTheHeightOfTheLine(font: Font) async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).png")
        try UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).pngData { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let loaded = await CustomEmojiImages.load([":parrot:": url])
        try #require(loaded.count == 1)

        func size(of emoji: [String: URL]) -> CGSize {
            UIHostingController(rootView: CustomEmojiText(text: "Ann :parrot:", emoji: emoji).font(font))
                .sizeThatFits(in: CGSize(width: 1000, height: 1000))
        }
        let plain = size(of: [:])
        let withPicture = size(of: [":parrot:": url])
        #expect(withPicture.width < plain.width)
        #expect(abs(withPicture.height - plain.height) < 1)
    }

    @Test
    func linesThatNeedTheSamePictureShareOneDownload() async throws {
        let url = try #require(URL(string: "https://e.example/shared.png"))
        var downloads = 0
        var answers = 0
        func ask() -> Task<Void, Never> {
            Task {
                let picture = await CustomEmojiImages.picture(at: url) { _ in
                    downloads += 1
                    try? await Task.sleep(for: .milliseconds(50))
                    return UIImage()
                }
                answers += picture == nil ? 0 : 1
            }
        }

        for line in [ask(), ask(), ask(), ask()] { await line.value }
        #expect(downloads == 1)
        #expect(answers == 4)

        await ask().value
        #expect(downloads == 2)
    }

    @Test
    func pictureInFeedTextIsAsTallAsTheLineAndKeepsTheLink() throws {
        let font = UIFont.systemFont(ofSize: 17)
        let link = try #require(URL(string: "https://e.example/post"))
        let text = NSAttributedString(string: "Hi :parrot:", attributes: [.font: font, .link: link])
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 100), format: format).image { _ in }

        let result = CustomEmojiImages.text(text, with: [":parrot:": picture], font: font)

        #expect(result.length == 4)
        let attributes = result.attributes(at: 3, effectiveRange: nil)
        let attachment = try #require(attributes[.attachment] as? NSTextAttachment)
        #expect(abs(attachment.bounds.height - (font.ascender - font.descender)) < 0.01)
        #expect(abs(attachment.bounds.width - 2 * attachment.bounds.height) < 0.01)
        #expect(attributes[.link] as? URL == link)
        #expect(CustomEmojiImages.text(text, with: [:], font: font) == text)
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
