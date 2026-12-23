import Foundation
@testable import HackersPub
import Testing

struct ArticleMediumURLsTests {
    @Test func anUploadedImageAppearsInThePreview() {
        var urls = ArticleMediumURLs()
        urls.record("https://media.example/a.webp?x=1&y=2", forKey: "key-1")

        let html = urls.html(fromMarkdown: "Text ![A cat](hp-medium:key-1) ![Unknown](hp-medium:key-2)")

        #expect(html.contains(#"src="https://media.example/a.webp?x=1&amp;y=2""#))
        #expect(!html.contains("hp-medium:key-1"))
        #expect(html.contains("hp-medium:key-2"))
    }

    @Test func markdownThatShowsAKeyAsCodeStaysAsWritten() {
        var urls = ArticleMediumURLs()
        urls.record("https://media.example/a.webp", forKey: "key-1")

        #expect(urls.html(fromMarkdown: "`hp-medium:key-1`").contains("hp-medium:key-1"))
    }

    @Test func addressesAreLearnedFromTheServersHTML() {
        let markdown = """
        ![One](hp-medium:key-1)
        
        ![Outside](https://example.com/x.png) ![Two](hp-medium:key/2)
        
        ![Gone](hp-medium:key-3)
        """
        let rendered = """
        <p><img src="https://media.example/1.webp?a=1&amp;b=2" alt="One"> \
        <img src="https://example.com/blob.png" alt=":blob:" style="height: 1em"></p>
        <p><img src="https://example.com/x.png" alt="Outside"><img alt="Two" src="https://media.example/2.webp"></p>
        <p><img src="data:image/svg+xml;charset=UTF-8,%3Csvg" alt="Gone"></p>
        """
        var urls = ArticleMediumURLs()

        urls.learn(fromMarkdown: markdown, renderedHTML: rendered)

        #expect(urls.urls == [
            "key-1": "https://media.example/1.webp?a=1&b=2",
            "key/2": "https://media.example/2.webp"
        ])
    }

    @Test func aDifferentNumberOfImagesTeachesNothing() {
        var urls = ArticleMediumURLs()
        urls.learn(
            fromMarkdown: "![One](hp-medium:key-1) ![Two](hp-medium:key-2)",
            renderedHTML: #"<img src="https://media.example/2.webp">"#
        )
        #expect(urls.urls.isEmpty)
    }
}
