@testable import HackersPub
import Testing

struct HTMLTokenizerTests {
    @Test func tokenizerHasNoUnreachableThrowingPath() {
        let tokenize: (String) -> [HTMLToken] = HTMLTokenizer.tokenize

        #expect(tokenize("<p>safe</p>") == [
            .openTag(raw: "<p>", name: "p"),
            .text("safe"),
            .closeTag(raw: "</p>", name: "p")
        ])
    }

    @Test func commentIsConsumedAndNotExposedAsAToken() {
        let tokens = HTMLTokenizer.tokenize("<p>A<!-- <script> -->B</p><p>rest</p>")

        #expect(tokens == [
            .openTag(raw: "<p>", name: "p"),
            .text("A"),
            .text("B"),
            .closeTag(raw: "</p>", name: "p"),
            .openTag(raw: "<p>", name: "p"),
            .text("rest"),
            .closeTag(raw: "</p>", name: "p")
        ])
    }

    @Test func declarationProcessingInstructionAndCDATAAreConsumedWithoutTokens() {
        let tokens = HTMLTokenizer.tokenize(
            "<!DOCTYPE html><?xml version=\"1.0\"?><![CDATA[<script>ignored</script>]]><p>Visible</p>"
        )

        #expect(tokens == [
            .openTag(raw: "<p>", name: "p"),
            .text("Visible"),
            .closeTag(raw: "</p>", name: "p")
        ])
    }

    @Test func pseudoTagWithoutASCIILetterIsTokenizedAsText() {
        let tokens = HTMLTokenizer.tokenize("I <3 Swift> forever")

        #expect(tokens == [
            .text("I "),
            .text("<"),
            .text("3 Swift> forever")
        ])
    }

    @Test func unterminatedUnsafeCloseIsConsumedWithUnsafeContent() {
        let tokens = HTMLTokenizer.tokenize("<p>Hi</p><script>x</script")

        #expect(tokens == [
            .openTag(raw: "<p>", name: "p"),
            .text("Hi"),
            .closeTag(raw: "</p>", name: "p"),
            .openTag(raw: "<script>", name: "script"),
            .unsafeContent(raw: "x", name: "script")
        ])
    }

    @Test func unterminatedUnsafeOpenIsConsumedWithoutAToken() {
        let tokens = HTMLTokenizer.tokenize("<p>Hi</p><style")

        #expect(tokens == [
            .openTag(raw: "<p>", name: "p"),
            .text("Hi"),
            .closeTag(raw: "</p>", name: "p")
        ])
    }

    @Test func imageFormsAreVoidTagsEvenWhenAttributesContainGreaterThan() {
        let tokens = HTMLTokenizer.tokenize("<p><img alt=\"a>b\" src=\"u.jpg\"><img><img/></p>")

        #expect(tokens == [
            .openTag(raw: "<p>", name: "p"),
            .voidTag(raw: "<img alt=\"a>b\" src=\"u.jpg\">", name: "img"),
            .voidTag(raw: "<img>", name: "img"),
            .voidTag(raw: "<img/>", name: "img"),
            .closeTag(raw: "</p>", name: "p")
        ])
    }

    @Test func tokenizerSplitsASCIIDelimitersAcrossGraphemeClusterBoundaries() {
        let prependStyle = HTMLTokenizer.tokenize("\u{0600}<style>body{}</style><p>Ok</p>")
        #expect(prependStyle == [
            .text("\u{0600}"),
            .openTag(raw: "<style>", name: "style"),
            .unsafeContent(raw: "body{}", name: "style"),
            .closeTag(raw: "</style>", name: "style"),
            .openTag(raw: "<p>", name: "p"),
            .text("Ok"),
            .closeTag(raw: "</p>", name: "p")
        ])

        let zwjAfterCloseScript = HTMLTokenizer.tokenize("<script>evil</script>\u{200D}<p>After</p>")
        #expect(zwjAfterCloseScript == [
            .openTag(raw: "<script>", name: "script"),
            .unsafeContent(raw: "evil", name: "script"),
            .closeTag(raw: "</script>", name: "script"),
            .text("\u{200D}"),
            .openTag(raw: "<p>", name: "p"),
            .text("After"),
            .closeTag(raw: "</p>", name: "p")
        ])

        let zwjAfterOpenTag = HTMLTokenizer.tokenize("<p>\u{200D}Hi</p>")
        #expect(zwjAfterOpenTag == [
            .openTag(raw: "<p>", name: "p"),
            .text("\u{200D}Hi"),
            .closeTag(raw: "</p>", name: "p")
        ])

        let combiningAfterQuote = HTMLTokenizer.tokenize("<img alt=\"a\"\u{0301} src=\"u.jpg\">")
        #expect(combiningAfterQuote == [
            .voidTag(raw: "<img alt=\"a\"\u{0301} src=\"u.jpg\">", name: "img")
        ])

        let graphemeClusteredEntity = HTMLTokenizer.tokenize("\u{0600}&amp;\u{0301}")
        #expect(graphemeClusteredEntity == [
            .text("\u{0600}"),
            .entity(raw: "&amp;", decoded: "&"),
            .text("\u{0301}")
        ])
    }

    @Test func tokenizerHandlesAdversarialUnclosedTagInputsInLinearTime() {
        let clock = ContinuousClock()
        let elapsed = clock.measure {
            let strayLessThan = String(repeating: "<", count: 32_000)
            let strayTokens = HTMLTokenizer.tokenize(strayLessThan)
            #expect(strayTokens.count == 32_000)

            let strayWithClose = strayLessThan + ">"
            let strayWithCloseTokens = HTMLTokenizer.tokenize(strayWithClose)
            #expect(strayWithCloseTokens.count == 32_001)
            #expect(strayWithCloseTokens.last == .text(">"))

            let unclosedTags = String(repeating: "<a ", count: 12_000)
            let unclosedTagTokens = HTMLTokenizer.tokenize(unclosedTags)
            #expect(unclosedTagTokens.count == 24_000)

            let contiguousPseudoTags = String(repeating: "<a", count: 12_000)
            let contiguousTokens = HTMLTokenizer.tokenize(contiguousPseudoTags)
            #expect(contiguousTokens.count == 24_000)

            let unclosedQuotedTags = String(repeating: "<a x=\"", count: 12_001) + ">"
            let unclosedQuotedTokens = HTMLTokenizer.tokenize(unclosedQuotedTags)
            #expect(!unclosedQuotedTokens.isEmpty)

            let quoteHidingClose = String(repeating: "<a ", count: 12_000) + "\" >"
            let quoteHidingCloseTokens = HTMLTokenizer.tokenize(quoteHidingClose)
            #expect(quoteHidingCloseTokens.first == .text("<"))
        }

        #expect(elapsed < .seconds(2))
    }
}
