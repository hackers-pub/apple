import CoreText
@testable import HackersPub
import Testing
import UIKit

@MainActor
struct HTMLRubyTests {
    @Test(arguments: [
        ("<ruby>漢字<rt>かんじ</rt></ruby>を読む", "漢字(かんじ)を読む"),
        ("<ruby>漢字<rp>(</rp><rt>かんじ</rt><rp>)</rp></ruby>", "漢字(かんじ)"),
        ("<ruby>漢<rt>かん</rt>字<rt>じ</rt></ruby>", "漢(かん)字(じ)"),
        ("<ruby>漢字<rt></rt></ruby>です", "漢字です"),
        ("<ruby><b>漢字</b><rt lang=\"ja\"><i>かんじ</i></rt></ruby>", "<b>漢字</b>(かんじ)"),
        ("<ruby>A&amp;B<rt>and &lt;", "A&amp;B(and &lt;)"),
        ("<p>no ruby</p>", "<p>no ruby</p>")
    ])
    func readingFollowsTheWordInBrackets(html: String, expected: String) {
        #expect(HTMLRuby.bracketed(html) == expected)
    }

    @Test
    func fallbackTextKeepsTheReadingApart() {
        let html = "<p>私は<ruby>漢字<rt>かんじ</rt></ruby>を読む。</p>"
        #expect(HTMLVisibleTextFallback.text(from: html) == "私は漢字(かんじ)を読む。")
    }

    @Test
    func labelGetsTheReadingAboveTheWord() async throws {
        let html = "<p>私は<ruby>漢字<rp>(</rp><rt>かんじ</rt><rp>)</rp></ruby>を<b><ruby>勉強<rt>べんきょう</rt></ruby></b>する。</p>"
        let text = try await HTMLTextRenderer.attributedString(
            cacheKey: UUID().uuidString,
            html: html,
            uiFont: .systemFont(ofSize: 17),
            uiColor: .label
        )

        #expect(text.string == "私は漢字を勉強する。")
        var words: [String] = []
        text.enumerateAttribute(HTMLRuby.attribute, in: NSRange(location: 0, length: text.length)) { value, range, _ in
            if value != nil { words.append((text.string as NSString).substring(with: range)) }
        }
        #expect(words == ["漢字", "勉強"])
        #expect(HTMLRuby.bracketed(text).string == "私は漢字(かんじ)を勉強(べんきょう)する。")
    }

    @Test
    func linkAfterALongReadingIsFoundWhereItIsDrawn() async throws {
        let text = try await HTMLTextRenderer.attributedString(
            cacheKey: UUID().uuidString,
            html: "<p><ruby>承<rt>うけたまわ</rt></ruby>って<ruby>勉強<rt>べんきょう</rt></ruby><a href=\"https://e.example\">る</a></p>",
            uiFont: .systemFont(ofSize: 17),
            uiColor: .label
        )
        let storage = NSTextStorage(attributedString: text)
        let layoutManager = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: 300, height: 1000))
        container.lineFragmentPadding = 0
        layoutManager.addTextContainer(container)
        storage.addLayoutManager(layoutManager)

        let label = UILabel()
        label.attributedText = text
        let drawnEnd = label.sizeThatFits(CGSize(width: 300, height: 100)).width
        let link = layoutManager.boundingRect(forGlyphRange: NSRange(location: text.length - 1, length: 1), in: container)
        #expect(abs(link.maxX - drawnEnd) < 1)
        // Both words are as wide as their readings, five characters at half the size each.
        #expect(link.minX > 2 * 5 * 8 + 2 * 15)
    }
}
