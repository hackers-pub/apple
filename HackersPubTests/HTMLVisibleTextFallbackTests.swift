@testable import HackersPub
import Testing

struct HTMLVisibleTextFallbackTests {
    @Test
    func initialFallbackUsesOnlyVisibleText() {
        let html = """
        <p>Hello <strong>world</strong></p>
        <!-- invisible note -->
        <script>alert('never visible')</script>
        <style>.hidden { display: none; }</style>
        <p>Second&nbsp;line</p>
        """

        #expect(HTMLVisibleTextFallback.text(from: html) == "Hello world Second line")
    }

    @Test
    func initialFallbackNeverTreatsMalformedTagsAsExecutableContent() {
        let html = "Before <script without close"

        #expect(HTMLVisibleTextFallback.text(from: html) == "Before")
    }

    @Test
    func rawTextPrefixesDoNotExposeScriptOrStyleBodiesBeforeTheExactClosingTag() {
        let html = """
        <p>Before</p>
        <script>script hidden</scripture><p>still script hidden</p></ScRiPt >
        <p>Between</p>
        <style>style hidden</stylesheet><p>still style hidden</p></STYLE/>
        <p>After</p>
        """

        #expect(HTMLVisibleTextFallback.text(from: html) == "Before Between After")
    }

    @Test
    func manyOrdinaryTagsUseBoundedUnsafeTagPrefixWork() {
        let visibleParts = (0 ..< 2000).map { "visible-\($0)" }
        let ordinaryHTML = visibleParts.map { "<p>\($0)</p>" }.joined()
        let html = ordinaryHTML + """
        <ScRiPt>hidden script body</sCrIpT>
        <StYlE>hidden style body</sTyLe>
        <p>After</p>
        """

        let result = HTMLVisibleTextFallback.scan(html)

        #expect(result.text == (visibleParts + ["After"]).joined(separator: " "))
        #expect(result.unsafeTagPrefixCharactersInspected <= html.count * 4)
    }

    @Test
    func preservesTextAfterStrayAndUnclosedNonUnsafeAngleBrackets() {
        #expect(HTMLVisibleTextFallback.text(from: "1 < 2 and more") == "1 < 2 and more")
        #expect(HTMLVisibleTextFallback.text(from: "a < b > c") == "a < b > c")
        #expect(HTMLVisibleTextFallback.text(from: "I <3 Swift> forever") == "I <3 Swift> forever")
        #expect(HTMLVisibleTextFallback.text(from: "Before <span without close") == "Before <span without close")
        #expect(HTMLVisibleTextFallback.text(from: "Before <script without close") == "Before")
        #expect(HTMLVisibleTextFallback.text(from: "Before <style without close") == "Before")
        #expect(HTMLVisibleTextFallback.text(from: "Before <!-- unclosed comment") == "Before")
    }

    @Test
    func stripsGraphemeClusteredUnsafeBlocksAndHandlesCombiningDelimiters() {
        let prependStyle = HTMLVisibleTextFallback.text(
            from: "\u{0600}<style>body{display:none}</style><p>Safe</p>"
        )
        #expect(!prependStyle.contains("display:none"))
        #expect(prependStyle.contains("Safe"))

        let zwjAfterScriptClose = HTMLVisibleTextFallback.text(
            from: "<script>evil()</script>\u{200D}<p>After</p>"
        )
        #expect(!zwjAfterScriptClose.contains("evil"))
        #expect(zwjAfterScriptClose == "\u{200D} After")

        #expect(HTMLVisibleTextFallback.text(from: "<p title=\"a\"\u{0301}>Visible</p>") == "Visible")
        #expect(HTMLVisibleTextFallback.text(from: "<p>\u{200D}Hello</p>") == "\u{200D}Hello")
    }

    @Test
    func preservesEmojiJoinerSequencesWhileCollapsingWhitespace() {
        let text = HTMLVisibleTextFallback.text(from: "<p>👨‍👩‍👧\u{00A0}  🏳️‍🌈</p>")
        #expect(Array(text.utf8) == Array("👨‍👩‍👧 🏳️‍🌈".utf8))
    }

    @Test
    func handlesAdversarialUnclosedTagInputsInLinearTime() {
        let clock = ContinuousClock()
        let elapsed = clock.measure {
            let strayLessThan = String(repeating: "<", count: 32_000)
            #expect(HTMLVisibleTextFallback.text(from: strayLessThan) == strayLessThan)

            let strayWithClose = strayLessThan + ">"
            #expect(HTMLVisibleTextFallback.text(from: strayWithClose) == strayWithClose)

            let unclosedTags = String(repeating: "<a ", count: 12_000)
            let unclosedResult = HTMLVisibleTextFallback.text(from: unclosedTags)
            #expect(unclosedResult.hasPrefix("<a "))

            let quoteHidingClose = String(repeating: "<a ", count: 12_000) + "\" >"
            let quoteHidingResult = HTMLVisibleTextFallback.text(from: quoteHidingClose)
            #expect(quoteHidingResult.hasPrefix("<a "))

            let rawTextUnclosedClose = "Before <script>" + String(repeating: "</script ", count: 12_000)
            #expect(HTMLVisibleTextFallback.text(from: rawTextUnclosedClose) == "Before")
        }

        #expect(elapsed < .seconds(2))
    }
}
