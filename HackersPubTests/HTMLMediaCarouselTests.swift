import Foundation
@testable import HackersPub
import Kingfisher
import SwiftUI
import Testing
import UIKit

@MainActor
struct HTMLMediaCarouselTests {
    private func plan(_ media: [MediaItem], width: CGFloat = 390, scale: CGFloat = 2) -> HTMLContentRenderPlan {
        HTMLContentRenderPlan.make(.init(
            html: "",
            media: media,
            renderMode: .lightweightText,
            renderingContext: .feedPreview,
            hasTapHandler: false,
            sneakPeekPostId: nil,
            sneakPeekShareURL: nil,
            mediaContainerWidth: width,
            displayScale: scale
        ))
    }

    private func item(_ name: String, isSensitive: Bool = false, kind: PostMediaKind = .image) -> MediaItem {
        MediaItem(
            url: "https://e.example/\(name)", thumbnailUrl: nil, alt: nil, width: 400, height: 300,
            isSensitive: isSensitive, kind: kind
        )
    }

    @Test
    func viewerPagesOnlyThroughImagesTheReaderMaySee() {
        let media = plan([
            item("a"), item("hidden", isSensitive: true), item("clip", kind: .video), item("b"),
            item("chosen", isSensitive: true), item("file", kind: .unsupported("application/pdf"))
        ]).media

        let fromPlain = HTMLMediaCarousel.viewerItems(opening: media[3], in: media)
        #expect(fromPlain.items.map(\.url) == ["https://e.example/a", "https://e.example/b"])
        #expect(fromPlain.index == 1)

        let fromChosen = HTMLMediaCarousel.viewerItems(opening: media[4], in: media)
        #expect(fromChosen.items.map(\.url) == ["a", "b", "chosen"].map { "https://e.example/\($0)" })
        #expect(fromChosen.index == 2)
    }

    @Test
    func duplicatesKeepTheirWarningAndKind() {
        let items = MediaItem.disambiguatedItems([
            item("a", isSensitive: true, kind: .video), item("a", isSensitive: true, kind: .video)
        ])

        #expect(items.map(\.isSensitive) == [true, true])
        #expect(items.map(\.kind) == [.video, .video])
        #expect(items[0].id != items[1].id)
    }

    @Test(arguments: [
        ("https://e.example/clip.mp4", true),
        ("javascript:alert(1)", false),
        ("https://hackers.pub/verify?token=t&code=c", false),
        ("", false)
    ])
    func filesOpenOnlyFromSafeAddresses(address: String, isOpenable: Bool) {
        let item = MediaItem(url: address, thumbnailUrl: nil, alt: nil, width: nil, height: nil, kind: .video)

        #expect((HTMLMediaFileTile.openableURL(of: item) != nil) == isOpenable)
    }

    @Test(arguments: [(false, true), (true, false)])
    func aHiddenImageIsNotLoaded(isSensitive: Bool, loads: Bool) async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let url = FileManager.default.temporaryDirectory.appending(path: "carousel-\(UUID().uuidString).jpg")
        try UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300), format: format)
            .jpegData(withCompressionQuality: 0.5) { $0.fill(CGRect(x: 0, y: 0, width: 400, height: 300)) }
            .write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let item = MediaItem(
            url: url.absoluteString, thumbnailUrl: nil, alt: nil, width: 400, height: 300, isSensitive: isSensitive
        )
        let host = RendererViewHost(
            rendererEnvironment(
                HTMLContentView(html: "<p>x</p>", media: [item], renderMode: .lightweightText, renderingContext: .feedPreview),
                navigationCoordinator: NavigationCoordinator(),
                externalURLRouter: ExternalURLRouter()
            )
        )
        defer { host.close() }

        let window = try await host.firstSubview(ofType: UIView.self) { $0.window != nil && $0.bounds.width == 390 }
        let size = try #require(plan([item], scale: window.traitCollection.displayScale).media.first).downsamplingSize
        let processor = DownsamplingImageProcessor(size: size).identifier
        func isLoaded() -> Bool {
            ImageCache.default.imageCachedType(
                forKey: url.convertToSource().cacheKey,
                processorIdentifier: processor
            ).cached
        }
        if loads {
            try await waitForRenderer(attempts: 500, isLoaded)
        } else {
            try await Task.sleep(for: .seconds(1))
            #expect(!isLoaded())
        }
    }
}
