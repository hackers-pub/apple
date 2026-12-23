import Kingfisher
import UIKit

/// Loads the pictures of custom emoji for text that is drawn without a web view.
@MainActor
enum CustomEmojiImages {
    /// Enough pixels for the largest text size on a 3x display.
    private static let maximumPixelSize = CGSize(width: 256, height: 256)

    private static let options: KingfisherOptionsInfo = [
        .processor(DownsamplingImageProcessor(size: maximumPixelSize)),
        .scaleFactor(1),
        .onlyLoadFirstFrame
    ]

    private static var downloads: [URL: Task<UIImage?, Never>] = [:]

    /// The pictures that are already in memory, so that a scrolled row does not flicker.
    static func inMemory(_ sources: [String: URL]) -> [String: UIImage] {
        sources.compactMapValues { url in
            KingfisherManager.shared.cache.retrieveImageInMemoryCache(forKey: url.cacheKey, options: options)
        }
    }

    /// Leaves out what cannot be loaded; its shortcode then stays in the text.
    static func load(_ sources: [String: URL]) async -> [String: UIImage] {
        await withTaskGroup(of: (String, UIImage?).self) { group in
            for (shortcode, url) in sources {
                group.addTask { await (shortcode, picture(at: url)) }
            }
            var images: [String: UIImage] = [:]
            for await (shortcode, image) in group {
                images[shortcode] = image
            }
            return images
        }
    }

    /// Shares one download per address. If Kingfisher starts two at the same moment, it never answers the first.
    static func picture(
        at url: URL,
        download: @escaping @MainActor (URL) async -> UIImage? = { url in
            try? await KingfisherManager.shared.retrieveImage(with: url, options: options).image
        }
    ) async -> UIImage? {
        if let running = downloads[url] { return await running.value }
        let task = Task {
            defer { downloads[url] = nil }
            return await download(url)
        }
        downloads[url] = task
        return await task.value
    }

    /// The picture as tall as a line of text.
    static func image(_ image: UIImage, height: CGFloat) -> UIImage {
        guard let pixels = image.cgImage, height > 0 else { return image }
        return UIImage(cgImage: pixels, scale: CGFloat(pixels.height) / height, orientation: .up)
    }

    /// Puts the pictures in place of their shortcodes. Links stay links.
    static func text(
        _ text: NSAttributedString,
        with images: [String: UIImage],
        font: UIFont
    ) -> NSAttributedString {
        guard !images.isEmpty else { return text }
        let result = NSMutableAttributedString(attributedString: text)
        for (shortcode, picture) in images {
            var range = (result.string as NSString).range(of: shortcode)
            while range.location != NSNotFound {
                let attachment = NSTextAttachment()
                let height = font.ascender - font.descender
                attachment.image = image(picture, height: height)
                attachment.bounds = CGRect(
                    x: 0,
                    y: font.descender,
                    width: picture.size.height > 0 ? height * picture.size.width / picture.size.height : height,
                    height: height
                )
                let replacement = NSMutableAttributedString(attachment: attachment)
                replacement.addAttributes(
                    result.attributes(at: range.location, effectiveRange: nil),
                    range: NSRange(location: 0, length: replacement.length)
                )
                result.replaceCharacters(in: range, with: replacement)
                range = (result.string as NSString).range(of: shortcode)
            }
        }
        return result
    }
}
