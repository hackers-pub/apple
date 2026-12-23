import Foundation
@testable import HackersPub
import Testing

@MainActor
struct NotificationPostPreviewTests {
    @Test("[POST-20][TL-10] a stable post identifier exposes only the detail action")
    func stableIdentifierProducesDetailNavigationOnly() {
        let preview = NotificationPostPreview(
            postID: "  post-42  ",
            author: PostPreviewAuthor(
                name: "Ada <b>",
                handle: "@ada@example.com",
                avatarURL: "https://example.com/ada.png"
            ),
            title: "Preview title",
            published: "2026-07-12T10:30:00Z",
            excerpt: "Fallback content",
            summary: "<p>Summary content</p>",
            sensitive: false,
            media: [
                PostPreviewMedia(
                    url: "https://example.com/full.png",
                    thumbnailURL: "https://example.com/thumb.png",
                    alt: "A test thumbnail",
                    mimeType: "image/png",
                    sensitive: false
                )
            ]
        )

        let presentation = NotificationPostPreviewPresentation(preview: preview)

        #expect(preview.route?.postID == "post-42")
        #expect(presentation.action == .openDetail(postID: "post-42"))
        #expect(presentation.title == "Preview title")
        #expect(presentation.body == "Summary content")
        #expect(presentation.authorName == "Ada <b>")
        #expect(presentation.authorHandle == "@ada@example.com")
        #expect(presentation.published == "2026-07-12T10:30:00Z")
        #expect(!presentation.accessibilityLabel.contains("2026-07-12"), "VoiceOver reads the relative date")
        #expect(presentation.accessibilityLabel.contains(DateFormatHelper.relativeTime(from: "2026-07-12T10:30:00Z")))
        #expect(presentation.thumbnailURL == URL(string: "https://example.com/thumb.png"))
        #expect(presentation.thumbnailAlt == "A test thumbnail")
    }

    @Test("PERF-11: an excerpt is plain text, so markup characters in it are kept")
    func excerptIsNotParsedAsHTML() {
        let preview = NotificationPostPreview(
            postID: "post",
            author: nil,
            title: nil,
            published: nil,
            excerpt: "Use <b> when\n1 &lt; 2",
            summary: nil,
            sensitive: false,
            media: []
        )

        #expect(NotificationPostPreviewPresentation(preview: preview).body == "Use <b> when 1 &lt; 2")
    }

    private func media(_ name: String, type: String = "image/png", sensitive: Bool = false) -> PostPreviewMedia {
        PostPreviewMedia(
            url: "https://example.com/\(name)",
            thumbnailURL: nil,
            alt: name,
            mimeType: type,
            sensitive: sensitive
        )
    }

    private func presentation(
        summary: String? = nil,
        sensitive: Bool = false,
        media: [PostPreviewMedia]
    ) -> NotificationPostPreviewPresentation {
        NotificationPostPreviewPresentation(preview: NotificationPostPreview(
            postID: "post", author: nil, title: nil, published: nil, excerpt: summary ?? "",
            summary: summary, sensitive: sensitive, media: media
        ))
    }

    @Test("PRIV-2: a sensitive post shows its warning and no image")
    func sensitivePost() {
        let result = presentation(summary: "Spiders", sensitive: true, media: [media("spider.png")])
        #expect(result.isSensitive)
        #expect(result.body == "Spiders")
        #expect(result.thumbnailURL == nil)
        #expect(!result.accessibilityLabel.contains("spider.png"))
    }

    @Test("PRIV-2: a sensitive image is skipped, and a video without a thumbnail is not an image")
    func sensitiveMedia() {
        let result = presentation(media: [
            media("hidden.png", sensitive: true), media("clip.mp4", type: "video/mp4"), media("shown.png")
        ])
        #expect(!result.isSensitive)
        #expect(result.thumbnailURL == URL(string: "https://example.com/shown.png"))
        #expect(result.thumbnailAlt == "shown.png")
        #expect(presentation(media: [media("hidden.png", sensitive: true)]).thumbnailURL == nil)
    }

    @Test("[POST-20][TL-10] nil and partial preview fields degrade without a navigation action")
    func nilAndPartialFieldsAreSafeAndNonNavigableWithoutIdentity() {
        let blankIdentity = NotificationPostPreview(
            postID: " \n ",
            author: PostPreviewAuthor(name: nil, handle: " ", avatarURL: "not a URL"),
            title: " ",
            published: " ",
            excerpt: "   ",
            summary: nil,
            sensitive: false,
            media: [PostPreviewMedia(
                url: "not a URL",
                thumbnailURL: nil,
                alt: " ",
                mimeType: "image/png",
                sensitive: false
            )]
        )
        let invalidIdentity = NotificationPostPreview(
            postID: "post\u{0000}42",
            author: nil,
            title: nil,
            published: nil,
            excerpt: nil,
            summary: nil,
            sensitive: false,
            media: []
        )

        let blankPresentation = NotificationPostPreviewPresentation(preview: blankIdentity)
        let invalidPresentation = NotificationPostPreviewPresentation(preview: invalidIdentity)

        #expect(blankIdentity.route == nil)
        #expect(blankPresentation.action == nil)
        #expect(blankPresentation.title == nil)
        #expect(blankPresentation.body == nil)
        #expect(blankPresentation.authorName == nil)
        #expect(blankPresentation.published == nil)
        #expect(blankPresentation.thumbnailURL == nil)
        #expect(invalidIdentity.route == nil)
        #expect(invalidPresentation.action == nil)
    }

    @Test("FUN-18: previewPlainText preserves img alt text, strips unsafe blocks, and decodes &amp; last")
    func previewPlainTextPreservesImageAltTextAndDecodesAmpersandLast() {
        #expect(previewPlainText("&amp;lt;script&amp;gt;") == "&lt;script&gt;")
        #expect(
            previewPlainText(#"&lt;b&gt; &quot;hi&quot; &#39;a&#x27; &amp;&nbsp;done"#)
                == #"<b> "hi" 'a' & done"#
        )
        #expect(
            previewPlainText(#"<img alt=":wave:" src="https://example.com/wave.png">Hello"#)
                == ":wave: Hello"
        )
        #expect(
            previewPlainText(#"<img alt=':cat &amp;lt; dog:' src='https://example.com/cat.png'>"#)
                == ":cat &lt; dog:"
        )
        #expect(
            previewPlainText("<script>alert(1)</script><style>.x{}</style><p>Safe</p><p>Text</p>")
                == "Safe Text"
        )
        #expect(previewPlainText("1 < 2") == "1 < 2")
        #expect(previewPlainText("<script>alert(1)</script>") == nil)
    }
}
