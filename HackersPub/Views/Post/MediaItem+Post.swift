import Foundation

extension MediaItem {
    static func items(from media: [some MediaProtocol]) -> [MediaItem] {
        disambiguatedItems(
            media.map {
                MediaItem(
                    url: $0.url,
                    thumbnailUrl: $0.thumbnailUrl,
                    alt: $0.alt,
                    width: $0.width,
                    height: $0.height,
                    isSensitive: $0.sensitive,
                    kind: PostMediaKind(mimeType: $0.mimeType)
                )
            }
        )
    }
}
