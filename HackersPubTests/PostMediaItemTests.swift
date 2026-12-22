import Foundation
@testable import HackersPub
import Testing

struct PostMediaItemTests {
    @Test func attachmentsKeepTheirWarningAndKind() {
        let items = MediaItem.items(from: [
            medium("a.png", type: "image/png", isSensitive: true),
            medium("b.mp4", type: "video/mp4"),
            medium("c.ogg", type: "audio/ogg")
        ])

        #expect(items.map(\.isSensitive) == [true, false, false])
        #expect(items.map(\.kind) == [.image, .video, .unsupported("audio/ogg")])
    }

    private func medium(_ name: String, type: String, isSensitive: Bool = false) -> StubPostMedium {
        StubPostMedium(
            url: "https://remote.example/\(name)",
            thumbnailUrl: nil,
            alt: nil,
            width: nil,
            height: nil,
            mimeType: type,
            sensitive: isSensitive
        )
    }
}
