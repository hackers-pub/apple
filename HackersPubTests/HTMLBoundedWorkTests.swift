import Foundation
@testable import HackersPub
import Testing

/// Operation-count regressions for the SEC-4 linear-time requirement. These
/// assert bounded work directly instead of relying on wall-clock timing.
struct HTMLBoundedWorkTests {
    @Test
    func sanitizerRejectsUnmatchedClosingTagsWithoutRescanningTheOpenStack() {
        let depth = 8_000
        let input = String(repeating: "<div>", count: depth) + String(repeating: "</p>", count: depth)

        var metrics = HTMLServerContentSanitizer.WorkMetrics()
        let result = HTMLServerContentSanitizer.sanitize(input, metrics: &metrics)

        // Unmatched `</p>` tags are dropped and every `<div>` is closed once at
        // end of input. A stack rescan per stray close costs depth * depth.
        #expect(result == String(repeating: "<div>", count: depth) + String(repeating: "</div>", count: depth))
        #expect(metrics.openElementVisits <= depth)
        // Each stray `</p>` costs one count probe. A full-stack lookup compares
        // all `depth` open `<div>` entries per stray close: depth * depth =
        // 64,000,000 comparisons, far above this linear bound.
        #expect(metrics.closeLookupComparisons <= depth)
    }

    @Test
    func sanitizerClosesMatchedAndImplicitTagsWithLinearStackWork() {
        let count = 4_000
        let input = String(repeating: "<div><span>", count: count)
            + String(repeating: "</p></div>", count: count)

        var metrics = HTMLServerContentSanitizer.WorkMetrics()
        let result = HTMLServerContentSanitizer.sanitize(input, metrics: &metrics)

        // Every pushed element is popped exactly once, whether by an explicit
        // `</div>` that implicitly closes its `<span>` or at end of input.
        #expect(metrics.openElementVisits == count * 2)
        // Per `<div><span>` pair: one probe for `</p>`, one probe for `</div>`,
        // and two pop comparisons (`span`, then `div`). A full-stack lookup for
        // each `</p>` scans the remaining stack of 2k entries (k = count...1),
        // 2 * count * (count + 1) / 2 = 16,004,000 comparisons for count 4,000.
        #expect(metrics.closeLookupComparisons <= count * 4)
        #expect(result.hasPrefix("<div><span><div><span>"))
        #expect(result.hasSuffix("</span></div></span></div>"))
        #expect(!result.contains("</p>"))
    }

    @Test
    func sanitizerKeepsTagBalancingSemanticsWithPerNameCounts() {
        #expect(
            HTMLServerContentSanitizer.sanitize("<b><i>x</b>y</i><i>z")
                == "<b><i>x</i></b>y<i>z</i>"
        )
        #expect(
            HTMLServerContentSanitizer.sanitize("<div><div><p>a</div>b</div>c</div>")
                == "<div><div><p>a</p></div>b</div>c"
        )
    }

    @Test
    func tokenizerMemoizesAbsentProcessingInstructionTerminator() {
        let count = 8_000
        let input = String(repeating: "<?x>", count: count)

        var metrics = HTMLTokenizer.WorkMetrics()
        let tokens = HTMLTokenizer.tokenize(input, metrics: &metrics)

        // Each `<?x>` falls back to its `>`; the missing `?>` terminator is
        // searched for once instead of once per instruction.
        #expect(tokens.isEmpty)
        #expect(metrics.processingInstructionTerminatorBytes <= input.utf8.count)
    }

    @Test
    func tokenizerStillHonorsAPresentProcessingInstructionTerminator() {
        var metrics = HTMLTokenizer.WorkMetrics()
        let tokens = HTMLTokenizer.tokenize("<?php echo '<b>x</b>'; ?>after<?x>tail", metrics: &metrics)

        #expect(tokens == [.text("after"), .text("tail")])
        #expect(metrics.processingInstructionTerminatorBytes <= 40)
    }
}
