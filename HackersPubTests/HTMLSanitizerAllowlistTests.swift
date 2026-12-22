@testable import HackersPub
import SwiftUI
import Testing
import WebKit

/// Every tag and attribute added for formulas, ruby, direction, language and
/// footnotes, each with hostile variants.
struct HTMLSanitizerAllowlistTests {
    static let addedTags = HTMLAttributePolicy.mathTags.sorted() + ["bdi", "bdo", "ruby", "rp", "rt"]

    @Test(arguments: HTMLServerContentSanitizer.Output.allCases)
    func aMentionedPersonsNameIsSeparateFromTheHandle(output: HTMLServerContentSanitizer.Output) {
        let mention = #"<span class="at">@</span><span class="user">alice</span><span class="name">Alice</span>"#

        #expect(
            HTMLServerContentSanitizer.sanitize(mention, for: output)
                == "<span>@</span><span>alice</span> <span>Alice</span>"
        )
    }

    @Test(arguments: addedTags)
    func addedTagsKeepNoHostileAttributeOrContent(_ tag: String) {
        let hostile = "<\(tag) onclick=\"x()\" onload=x() style=\"color:red\" class=\"custom-emoji\" id=\"a\" "
            + "href=\"javascript:alert(1)\" src=\"javascript:alert(1)\" xlink:href=\"javascript:alert(1)\" "
            + "actiontype=\"statusline#javascript:alert(1)\" xmlns=\"http://www.w3.org/1999/xhtml\">"

        #expect(
            HTMLServerContentSanitizer.sanitize(hostile + "a<script>x()</script><style>x</style>b</\(tag)>")
                == "<\(tag)>ab</\(tag)>"
        )
    }

    @Test(arguments: addedTags)
    func addedTagsStayBalanced(_ tag: String) {
        #expect(HTMLServerContentSanitizer.sanitize("<\(tag)><b>x</\(tag)>y</b>") == "<\(tag)><b>x</b></\(tag)>y")
        #expect(HTMLServerContentSanitizer.sanitize("<\(tag)>x") == "<\(tag)>x</\(tag)>")
        #expect(HTMLServerContentSanitizer.sanitize("x</\(tag)>y") == "xy")
        #expect(HTMLServerContentSanitizer.sanitize("x<\(tag)") == "x&lt;\(tag)")
    }

    @Test(arguments: HTMLAttributePolicy.mathAttributes.flatMap { tag, names in names.map { (tag, $0) } })
    func mathAttributesAcceptOnlyKeywordsAndLengths(tag: String, name: String) {
        func attribute(_ value: String) -> String {
            HTMLServerContentSanitizer.sanitize("<\(tag) \(name)=\"\(value)\">x</\(tag)>")
        }
        #expect(attribute("0.5em center") == "<\(tag) \(name)=\"0.5em center\">x</\(tag)>")
        for value in [
            "javascript:alert(1)", "java&#115;cript&colon;x", "url(x)", "expression(x)", "a;b", "a\nb",
            "&quot; onclick=&quot;x()", "<script>", "", String(repeating: "a", count: 65)
        ] {
            #expect(attribute(value) == "<\(tag)>x</\(tag)>", "\(value)")
        }
    }

    static let attributeCases: [(input: String, expected: String)] = [
        ("<p dir=\"rtl\">x</p>", "<p dir=\"rtl\">x</p>"),
        ("<bdo dir=AUTO>x</bdo>", "<bdo dir=\"AUTO\">x</bdo>"),
        ("<p dir=\"javascript:x\">x</p>", "<p>x</p>"),
        ("<p dir=\"rtl&quot; onclick=&quot;x()\">x</p>", "<p>x</p>"),
        ("<p dir>x</p>", "<p>x</p>"),
        ("<p lang=\"ko\">x</p>", "<p lang=\"ko\">x</p>"),
        ("<span lang=\"zh-Hant-TW\">x</span>", "<span lang=\"zh-Hant-TW\">x</span>"),
        ("<p lang=\"javascript:x\">x</p>", "<p>x</p>"),
        ("<p lang=\"en&quot; onclick=&quot;x()\">x</p>", "<p>x</p>"),
        ("<p lang=\"en-\">x</p>", "<p>x</p>"),
        ("<p lang=\"e\">x</p>", "<p>x</p>"),
        ("<p lang=\"en-us-en-us-en-us-en-us-en-us-en-us-en-us\">x</p>", "<p>x</p>"),
        ("<h2 id=\"제목-1\">x</h2>", "<h2 id=\"제목-1\">x</h2>"),
        ("<li id=\"fn1\">x</li>", "<li id=\"fn1\">x</li>"),
        ("<h2 id=\"content-root\">x</h2>", "<h2>x</h2>"),
        ("<h2 id=\"Content-Root\">x</h2>", "<h2>x</h2>"),
        ("<h2 id=\"a b\">x</h2>", "<h2>x</h2>"),
        ("<h2 id=\"a&#10;b\">x</h2>", "<h2>x</h2>"),
        ("<h2 id='a\" onclick=\"x()'>x</h2>", "<h2>x</h2>"),
        ("<p id=\"a\">x</p>", "<p>x</p>"),
        ("<img id=\"a\" alt=\"x\">", "<img alt=\"x\">"),
        ("<a href=\"#fn1\" id=\"fnref1\">1</a>", "<a href=\"#fn1\" id=\"fnref1\">1</a>"),
        ("<a href=\"#\">x</a>", "<a>x</a>"),
        ("<a href=\"#content-root\">x</a>", "<a>x</a>"),
        ("<a href=\"#a b\">x</a>", "<a>x</a>"),
        ("<a href=\" #fn1\">x</a>", "<a>x</a>"),
        ("<a href=\"&#35;fn1\">x</a>", "<a href=\"#fn1\">x</a>"),
        ("<a href=\"java&#115;cript:x#fn1\">x</a>", "<a>x</a>"),
        ("<img src=\"#fn1\">", "<img>")
    ]

    @Test(arguments: attributeCases)
    func attributesAreValidated(input: String, expected: String) {
        #expect(HTMLServerContentSanitizer.sanitize(input) == expected)
    }

    @Test(arguments: [
        // Only svg may close itself. HTML ignores the slash on the others.
        ("a<svg/>b", "ab"),
        ("a<svg onload=\"x()\"/><script>x</script>b", "ab"),
        ("a<svg><path/></svg>b", "ab"),
        ("a<svg><svg/>hidden</svg>b", "ab"),
        ("a<script/>hidden</script>b", "ab"),
        ("a<style/>hidden</style>b", "ab"),
        ("a<iframe/>hidden</iframe>b", "ab"),
        ("<math><mspace width=\"1em\"/><mi>x</mi></math>", "<math><mspace width=\"1em\"></mspace><mi>x</mi></math>"),
        // TeX source and embedded markup are not shown beside the formula.
        (
            "<math><semantics><mi>x</mi><annotation encoding=\"application/x-tex\">x</annotation></semantics></math>",
            "<math><semantics><mi>x</mi></semantics></math>"
        ),
        (
            "<math><annotation-xml encoding=\"text/html\"><img src=x onerror=x()></annotation-xml><mi>x</mi></math>",
            "<math><mi>x</mi></math>"
        )
    ])
    func foreignContent(input: String, expected: String) {
        #expect(HTMLServerContentSanitizer.sanitize(input) == expected)
    }

    @Test(arguments: [
        ("<p><ruby>漢<rp>(</rp><rt>かん</rt><rp>)</rp></ruby></p>", "<p>漢(かん)</p>"),
        (
            "<p>a <math><semantics><mrow><msup><mi>x</mi><mn>2</mn></msup></mrow>"
                + "<annotation encoding=\"application/x-tex\">x^2 &lt; 1</annotation></semantics></math> b</p>",
            "<p>a x^2 &lt; 1 b</p>"
        ),
        ("<math><mi>x</mi></math>", "x"),
        ("<math><b>x<annotation>y</annotation></b></math>", "<b>xy</b>"),
        ("<math><mi>x</mi></math><annotation>y</annotation>", "xy"),
        ("<img src=\"https://e.example/a.png\" alt=\":party_parrot:\">", ":party_parrot:"),
        ("<a href=\"#fn1\" id=\"r\">1</a>", "<a>1</a>")
    ])
    func textOutputIsReadable(input: String, expected: String) {
        #expect(HTMLServerContentSanitizer.sanitize(input, for: .text) == expected)
    }

    @Test(arguments: HTMLServerContentSanitizer.Output.allCases)
    func repeatedFormulasAndSelfClosingTagsTakeLinearWork(_ output: HTMLServerContentSanitizer.Output) {
        for unit in ["<math>", "<math><annotation>", "<svg/>", "<annotation-xml/>", "<ruby><rt>"] {
            let input = String(repeating: unit, count: 6000)
            var metrics = HTMLServerContentSanitizer.WorkMetrics()
            _ = HTMLServerContentSanitizer.sanitize(input, for: output, metrics: &metrics)
            #expect(metrics.tagEndVisits <= input.utf8.count * 4, "\(unit)")
        }
    }

    /// Lets WebKit parse the sanitized markup, because a browser may read
    /// malformed foreign content differently from the sanitizer.
    @Test
    @MainActor
    func webKitFindsNothingExecutableInSanitizedForeignContent() async throws {
        let payloads = [
            "<math><mtext><table><mglyph><style><!--</style><img title=\"--&gt;&lt;img src=1 onerror=x()&gt;\">",
            "<math><annotation-xml encoding=\"text/html\"><style><img src onerror=x()></style></annotation-xml></math>",
            "<svg></p><style><a id=\"</style><img src=1 onerror=x()>\">",
            "<math href=\"javascript:x()\"><mi xlink:href=\"javascript:x()\">x</mi></math>",
            "<ruby><rt><p><math><mi></p><img src=x onerror=x()></mi></math></rt></ruby>",
            "<bdo dir=\"rtl\" onmouseover=x()><svg/onload=x()></bdo>",
            "<math><mi title='<img src=x onerror=x()>'>x</mi></math>"
        ]
        var height: CGFloat = 0
        let host = RendererViewHost(
            HTMLWebView(
                html: payloads.joined(separator: "<hr>") + "<p>end</p>",
                height: Binding(get: { height }, set: { height = $0 })
            )
        )
        defer { host.close() }
        let webView = try await host.firstSubview(ofType: WKWebView.self)
        try await waitForRenderer(attempts: 500) { height > 0 }

        let findings = try await webView.evaluateJavaScript("""
        Array.from(document.querySelectorAll('#content-root *')).flatMap(function(element) {
            var found = Array.from(element.attributes).filter(function(attribute) {
                return /^on/i.test(attribute.name) || /^\\s*javascript:/i.test(attribute.value)
                    || attribute.name === 'style';
            }).map(function(attribute) { return attribute.name; });
            return /^(script|style|iframe|svg|object|embed|form)$/i.test(element.tagName)
                ? found.concat(element.tagName) : found;
        }).join()
        """)
        #expect(findings as? String == "")
    }
}
