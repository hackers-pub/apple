@testable import HackersPub
import Testing

@MainActor
struct PostFeedPreviewTests {
    @Test func unlimitedPostPreviewStillSanitizesContent() {
        let preview = PostView<StubEngagementPost>.previewContent(
            from: "<style>p { color: red; }</style><p>Visible text</p>",
            maxLength: 0,
            readMoreText: "Read more"
        )

        #expect(preview.html.contains("<p>Visible text</p>"))
        #expect(!preview.html.contains("color: red"))
        #expect(preview.readMoreText == nil)
    }

    @Test func negativePostPreviewLimitDoesNotActAsUnlimited() {
        let preview = PostView<StubEngagementPost>.previewContent(
            from: "<p>Visible text</p>",
            maxLength: -1,
            readMoreText: "Read more"
        )

        #expect(preview.html.isEmpty)
        #expect(preview.readMoreText == nil)
    }

    @Test func truncatedPostPreviewCarriesReadMoreOutsideTheHTML() {
        let preview = PostView<StubEngagementPost>.previewContent(
            from: "<template>Hidden text</template><p>Visible text</p>",
            maxLength: 4,
            readMoreText: "Read more"
        )

        #expect(preview.html.contains("Visi"))
        #expect(!preview.html.contains("Hidd"))
        #expect(!preview.html.contains("Read more"))
        #expect(preview.readMoreText == "Read more")
    }
}
