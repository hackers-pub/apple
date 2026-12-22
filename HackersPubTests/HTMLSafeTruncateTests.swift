@testable import HackersPub
import Testing

struct HTMLSafeTruncateTests {
    struct Case: CustomTestStringConvertible, Sendable {
        let testDescription: String
        let html: String
        let limit: Int
        let expected: String

        init(_ name: String, _ html: String, limit: Int, _ expected: String) {
            testDescription = name
            self.html = html
            self.limit = limit
            self.expected = expected
        }
    }

    private static let family = "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}\u{200D}\u{1F466}"

    static let textCases = [
        Case("plain text", "Hello, World!", limit: 5, "Hello…"),
        Case("under the limit", "Short", limit: 100, "Short"),
        Case("exactly the limit", "12345", limit: 5, "12345"),
        Case("empty", "", limit: 10, ""),
        Case("zero limit", "Hello", limit: 0, ""),
        Case("named entity counts once", "A&amp;B", limit: 2, "A&amp;…"),
        Case("leading entity counts once", "&lt;tag&gt;", limit: 2, "&lt;t…"),
        Case("numeric entity counts once", "A&#x27;B", limit: 2, "A&#x27;…"),
        Case("entity is never split", "&amp;test", limit: 1, "&amp;…"),
        Case("entities in sequence", "&lt;&gt;&amp;", limit: 2, "&lt;&gt;…"),
        Case(
            "emoji with a modifier counts once",
            "Hi \u{1F44B}\u{1F3FB} there",
            limit: 4,
            "Hi \u{1F44B}\u{1F3FB}…"
        ),
        Case("Korean", "안녕하세요 반갑습니다", limit: 5, "안녕하세요…"),
        Case("emoji and text", "<p>Hello 🌍🌎🌏</p>", limit: 8, "<p>Hello 🌍🌎…</p>"),
        Case("joined emoji is never split", "A\(family)B", limit: 2, "A\(family)…")
    ]

    static let structureCases = [
        Case(
            "nested tags are closed",
            "<p><strong><em>Hello, World!</em></strong></p>",
            limit: 5,
            "<p><strong><em>Hello…</em></strong></p>"
        ),
        Case("nested tags under the limit", "<p><strong>Hi</strong></p>", limit: 100, "<p><strong>Hi</strong></p>"),
        Case(
            "later paragraphs are dropped",
            "<p>First paragraph</p><p>Second paragraph</p>",
            limit: 10,
            "<p>First para…</p>"
        ),
        Case(
            "link",
            #"<a href="https://example.com">Click here</a>"#,
            limit: 5,
            #"<a href="https://example.com">Click…</a>"#
        ),
        Case(
            "link inside a paragraph",
            #"<p>Visit <a href="https://example.com">our website</a> today</p>"#,
            limit: 12,
            #"<p>Visit <a href="https://example.com">our we…</a></p>"#
        ),
        Case("line break", "Hello<br>World", limit: 8, "Hello<br>Wor…"),
        Case("self-closing line break", "Line1<br/>Line2", limit: 8, "Line1<br/>Lin…"),
        Case("rule", "Before<hr>After", limit: 8, "Before<hr>Af…"),
        Case(
            "code block",
            "<pre><code>let x = 42\nprint(x)</code></pre>",
            limit: 10,
            "<pre><code>let x = 42…</code></pre>"
        ),
        Case(
            "inline code",
            "Use <code>swift build</code> to compile",
            limit: 15,
            "Use <code>swift build…</code>"
        ),
        Case("ellipsis follows the text", "<p>Long text that needs truncation</p>", limit: 9, "<p>Long text…</p>"),
        Case(
            "ellipsis precedes closing tags",
            "<div><p><em>Hello World</em></p></div>",
            limit: 5,
            "<div><p><em>Hello…</em></p></div>"
        ),
        Case("no ellipsis under the limit", "<p>Short</p>", limit: 100, "<p>Short</p>"),
        Case("tags without text", "<div><br><hr></div>", limit: 10, "<div><br><hr></div>"),
        Case(
            "deep nesting",
            "<div><section><article><p><span><strong><em>Deep text here"
                + "</em></strong></span></p></article></section></div>",
            limit: 4,
            "<div><section><article><p><span><strong><em>Deep…"
                + "</em></strong></span></p></article></section></div>"
        ),
        Case(
            "delimiters inside attribute values",
            #"<a href="https://example.com?a=1&b=2" title="Click > here">Link text</a>"#,
            limit: 4,
            #"<a href="https://example.com?a=1&b=2" title="Click > here">Link…</a>"#
        ),
        Case("whitespace is kept", "<p>  Hello  World  </p>", limit: 8, "<p>  Hello …</p>"),
        Case("one character", "<p>Hello</p>", limit: 1, "<p>H…</p>"),
        Case("empty sibling tags", "<b></b><i></i><p>Text</p>", limit: 2, "<b></b><i></i><p>Te…</p>")
    ]

    static let malformedAndUnsafeCases = [
        Case("unclosed tags are closed", "<p><strong>Hello World", limit: 5, "<p><strong>Hello…</strong></p>"),
        Case("extra closing tag", "<p>Hello</p></div>", limit: 100, "<p>Hello</p></div>"),
        Case("nested inline tags", "<b><i>Hello World</i></b>", limit: 5, "<b><i>Hello…</i></b>"),
        Case(
            "closing tag in another case",
            "<DIV>Hello</div><p>World more</p>",
            limit: 9,
            "<DIV>Hello</div><p>Worl…</p>"
        ),
        Case(
            "script",
            "<p>Hello</p><script>alert('xss')</script><p>World</p>",
            limit: 100,
            "<p>Hello</p><p>World</p>"
        ),
        Case("style", "<style>body { color: red; }</style><p>Hello World</p>", limit: 100, "<p>Hello World</p>"),
        Case(
            "comment holding a script tag",
            "<p>A<!-- <script> -->B</p><p>rest of post</p>",
            limit: 100,
            "<p>AB</p><p>rest of post</p>"
        ),
        Case(
            "declaration, processing instruction and CDATA",
            #"<!DOCTYPE html><?xml version="1.0"?><![CDATA[hidden]]><p>RealText</p>"#,
            limit: 8,
            "<p>RealText</p>"
        ),
        Case("comment does not use the limit", "<!-- abcdefghij --><p>RealText</p>", limit: 8, "<p>RealText</p>"),
        Case("angle bracket that starts no tag", "I <3 Swift> forever", limit: 4, "I <3…"),
        Case("unterminated script close", "<p>Hi</p><script>x</script", limit: 100, "<p>Hi</p>"),
        Case("unterminated style open", "<p>Hi</p><style", limit: 100, "<p>Hi</p>"),
        Case("only malformed script", "<script>alert('x')</script", limit: 100, "")
    ]

    static let imageCases = [
        Case("image", #"<p>Text <img src="photo.jpg"> more text</p>"#, limit: 100, "<p>Text  more text</p>"),
        Case(
            "quoted angle bracket leaves no residue",
            #"<p>x<img alt="a>b" src="u.jpg">y</p>"#,
            limit: 100,
            "<p>xy</p>"
        ),
        Case("bare and self-closing images", "<p>a<img>b<img/>c</p>", limit: 100, "<p>abc</p>"),
        Case("image in truncated output", #"<p><img alt="a>b" src="u.jpg">abc</p>"#, limit: 1, "<p>a…</p>")
    ]

    @Test(arguments: textCases + structureCases + malformedAndUnsafeCases + imageCases)
    func truncatesByVisibleTextAndKeepsStructure(_ testCase: Case) {
        let result = testCase.html.htmlTruncatedContent(maxLength: testCase.limit)

        #expect(result == HTMLTruncatedContent(html: testCase.expected, readMoreText: nil))
    }

    @Test(arguments: [
        Case(
            "under the limit",
            #"<p>Text <img src="photo.jpg"> more text</p>"#,
            limit: 100,
            #"<p>Text <img src="photo.jpg"> more text</p>"#
        ),
        Case(
            "truncated",
            #"<p><img alt="a>b" src="u.jpg">abc</p>"#,
            limit: 1,
            #"<p><img alt="a>b" src="u.jpg">a…</p>"#
        )
    ])
    func keepsImagesWhenRequested(_ testCase: Case) {
        let result = testCase.html.htmlTruncatedContent(maxLength: testCase.limit, keepImageTag: true)

        #expect(result.html == testCase.expected)
    }

    @Test
    func customEllipsis() {
        #expect("Hello World".htmlTruncatedContent(maxLength: 5, ellipsis: " [...]").html == "Hello [...]")
    }

    // MARK: - Out-of-band read-more label

    @Test
    func truncatedContentReturnsReadMoreOutsideTheHTML() {
        let html = #"<p><strong><a href="https://example.com">Long linked text</a></strong></p>"#
        let result = html.htmlTruncatedContent(maxLength: 4, readMoreText: "Read more")

        #expect(result.html == #"<p><strong><a href="https://example.com">Long…</a></strong></p>"#)
        #expect(result.readMoreText == "Read more")
    }

    @Test(arguments: [
        ("<p>Short</p>", 50, "Read more", "<p>Short</p>"),
        ("<p>Hello</p>", 0, "Read more", ""),
        ("<p>Hello World</p>", 5, "", "<p>Hello…</p>")
    ])
    func readMoreIsNilWhenThereIsNothingToShow(html: String, limit: Int, readMoreText: String, expected: String) {
        let result = html.htmlTruncatedContent(maxLength: limit, readMoreText: readMoreText)

        #expect(result == HTMLTruncatedContent(html: expected, readMoreText: nil))
    }
}
