@testable import HackersPub
import Testing
import UIKit

struct HTMLStylesTests {
    @Test(arguments: [
        HTMLStyles.generateCSS(fontSize: 17, fontFamily: "-apple-system"),
        HTMLStyles.generateComposePreviewCSS(fontSize: 17, fontFamily: "-apple-system")
    ])
    func contentCSSIsResponsiveAndDeclaresAdaptiveColorScheme(_ css: String) {
        #expect(css.contains("html {\n    color-scheme: light dark;"))
        #expect(css.contains("img, video {\n    max-width: 100%;\n    height: auto;"))
        #expect(css.contains("table {\n    display: block;\n    max-width: 100%;\n    overflow-x: auto;"))
        #expect(css.contains("pre {\n    max-width: 100%;"))
        #expect(css.contains("a {\n    color: light-dark(#007AFF, #0A84FF);"))
    }
}
