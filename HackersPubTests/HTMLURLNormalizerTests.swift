import Foundation
@testable import HackersPub
import Testing

struct HTMLURLNormalizerTests {
    @Test(arguments: [
        (
            "https://example.com/a%20b?query=one%20two#frag%20ment",
            "https://example.com/a%20b?query=one%20two#frag%20ment"
        ),
        (
            "https://example.com/한글?q=😀#조각",
            "https://example.com/%ED%95%9C%EA%B8%80?q=%F0%9F%98%80#%EC%A1%B0%EA%B0%81"
        ),
        ("https://example.com/a b?q=x y#frag z", "https://example.com/a%20b?q=x%20y#frag%20z"),
        (
            "https://bücher.example/한글%2f?q=one%20two 🙂#frag%2b#next",
            "https://xn--bcher-kva.example/%ED%95%9C%EA%B8%80%2f?q=one%20two%20%F0%9F%99%82#frag%2b%23next"
        ),
        (" https://example.com/p?q=a%2Bb&x=1#frag?z=2 ", "https://example.com/p?q=a%2Bb&x=1#frag?z=2")
    ])
    func normalizerPreservesExistingEscapesAndCanonicalizesUnicodeWhitespaceQueryAndFragment(
        _ raw: String,
        _ expected: String
    ) {
        #expect(HTMLURLNormalizer.normalize(raw)?.absoluteString == expected)
    }

    @Test(arguments: [
        "",
        "https://example.com/%zz",
        "https://example.com/%2",
        "not a URL",
        "https:///missing-host",
        "\u{0001}https://example.com/한글"
    ])
    func normalizerRejectsMalformedOrHostlessURLs(_ raw: String) {
        #expect(HTMLURLNormalizer.normalize(raw) == nil)
    }

    @Test(arguments: [
        "shortcuts://run-shortcut?name=evil",
        "hackerspub://post/123",
        "javascript:alert(1)",
        "JaVaScRiPt://example.com/한글%20",
        "%6Aavascript://example.com/한글%20",
        " \tjavascript:alert(1)",
        "javascript://example.com/%0aalert(1)",
        "data:text/html,unsafe",
        "file:///etc/passwd",
        "mailto:user@example.com",
        "tel://1234567890"
    ])
    func normalizerRejectsNonHTTPSchemes(_ raw: String) {
        #expect(HTMLURLNormalizer.normalize(raw) == nil)
    }

    @Test(arguments: [
        ("http://example.com/path", "http"),
        ("HTTPS://example.com/path", "https")
    ])
    func normalizerAllowsHTTPAndHTTPSSchemesCaseInsensitively(
        _ raw: String,
        _ expectedScheme: String
    ) {
        let normalized = HTMLURLNormalizer.normalize(raw)
        #expect(normalized?.scheme?.lowercased() == expectedScheme)
        #expect(normalized?.host == "example.com")
        #expect(normalized?.path == "/path")
    }

    @Test
    func normalizerKeepsTheAuthoritySeparateFromTheResource() throws {
        let url = try #require(HTMLURLNormalizer.normalize("https://user@evil.test%2F@good.test/"))
        #expect(url.host() == "good.test")
        #expect(url.absoluteString == "https://user%40evil.test%252F@good.test/")
    }

    @Test
    func normalizerValidatesPercentEscapesByUTF8BytesAcrossGraphemeClusters() {
        #expect(
            HTMLURLNormalizer.normalize("https://example.com/a%2F\u{0301}")?.absoluteString
                == "https://example.com/a%2F%CC%81"
        )
        #expect(
            HTMLURLNormalizer.normalize("https://example.com/\u{0600}%20ok")?.absoluteString
                == "https://example.com/%D8%80%20ok"
        )
        #expect(HTMLURLNormalizer.normalize("https://example.com/\u{0600}%zz") == nil)
        #expect(HTMLURLNormalizer.normalize("https://example.com/\u{0600}%2") == nil)
        #expect(HTMLURLNormalizer.normalize("https://example.com/\u{0600}%") == nil)
    }
}
