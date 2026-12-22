import Foundation
@testable import HackersPub
import SwiftUI
import Testing
import UIKit
import WebKit

/// Repeatable measurements of rendering work. Durations are printed, not
/// asserted, because they depend on the machine.
@MainActor
struct HTMLPerformanceTests {
    private func report(_ name: String, _ value: Any) {
        print("PERF \(name): \(value)")
    }

    @Test
    func dates() {
        let clock = ContinuousClock()
        let stamps = (0 ..< 500).map { "2025-01-01T11:\(10 + $0 % 50):00.\(100 + $0)Z" }
        report("relativeTime x500", clock.measure { for stamp in stamps { _ = DateFormatHelper.relativeTime(from: stamp) } })
        report("fullDateTime x500", clock.measure { for stamp in stamps { _ = DateFormatHelper.fullDateTime(from: stamp) } })
    }

    @Test
    func article() async throws {
        let sections = (0 ..< 20).map { index in
            "<h2 id=\"s\(index)\">Heading \(index)</h2>"
                + String(repeating: "<p>Paragraph of an article that wraps over a few lines on a phone.</p>", count: 8)
        }
        let toc = (0 ..< 20).map { ArticleTOCItem(id: "s\($0)", title: "Heading \($0)", level: 1, children: []) }
        let clock = ContinuousClock()
        let start = clock.now
        let host = RendererViewHost(
            rendererEnvironment(
                ScrollView {
                    ArticleContentPane(html: sections.joined(), toc: toc, media: [], onAnchorSelected: { _ in })
                },
                navigationCoordinator: NavigationCoordinator(),
                externalURLRouter: ExternalURLRouter()
            )
        )
        defer { host.close() }
        _ = try await host.firstSubview(ofType: WKWebView.self)
        report("article main-thread mount", clock.now - start)
        try await waitForRenderer(attempts: 1500) {
            let webViews = host.subviews(ofType: WKWebView.self)
            return !webViews.isEmpty && webViews.allSatisfy { $0.bounds.height > 250 }
        }
        try await Task.sleep(for: .milliseconds(500))
        let count = host.subviews(ofType: WKWebView.self).count
        report("article web views", count)
        #expect(count == 1)
    }

    @Test
    func cachedRow() async throws {
        let html = "<p>Row \(UUID().uuidString) <a href=\"https://example.com/a-rather-long-address\">with a link</a></p>"
            + "<p><strong>Second</strong> <em>paragraph</em> <code>of</code> the row</p>"
        func row() -> some View {
            rendererEnvironment(
                ScrollView {
                    HTMLContentView(
                        html: html,
                        media: [],
                        renderMode: .lightweightText,
                        renderingContext: .feedPreview,
                        onTap: {}
                    )
                },
                navigationCoordinator: NavigationCoordinator(),
                externalURLRouter: ExternalURLRouter()
            )
        }
        func heights(of host: RendererViewHost, for duration: Duration) async throws -> [CGFloat] {
            var seen: [CGFloat] = []
            let end = ContinuousClock.now + duration
            while ContinuousClock.now < end {
                host.layout()
                let height = host.subviews(ofType: UIScrollView.self).first?.contentSize.height ?? 0
                if height > 0, seen.last != height { seen.append(height) }
                try await Task.sleep(for: .milliseconds(5))
            }
            return seen
        }

        let first = RendererViewHost(row())
        try await waitForRenderer {
            (first.subviews(ofType: SelfSizingHTMLLabel.self).first?.attributedText?.length ?? 0) > 0
        }
        _ = try await heights(of: first, for: .milliseconds(300))
        first.close()

        let second = RendererViewHost(row())
        defer { second.close() }
        let seen = try await heights(of: second, for: .milliseconds(600))
        report("cached row heights", seen)
        #expect(seen.count == 1)
    }

    @Test
    func labelMeasurement() async throws {
        let html = String(repeating: "<p>A paragraph of a long quoted article, with some words in it.</p>", count: 380)
        let label = SelfSizingHTMLLabel()
        label.numberOfLines = 0
        label.contentKey = UUID().uuidString
        label.attributedText = try await HTMLTextRenderer.attributedString(
            cacheKey: UUID().uuidString,
            html: html,
            uiFont: .systemFont(ofSize: 17),
            uiColor: .label
        )
        report("label measurement x50", ContinuousClock().measure {
            for _ in 0 ..< 50 { _ = label.measuredHeight(for: 320) }
        })
    }

    @Test
    func viewerDecodeSize() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let url = FileManager.default.temporaryDirectory.appending(path: "viewer-\(UUID().uuidString).jpg")
        try UIGraphicsImageRenderer(size: CGSize(width: 6000, height: 3000), format: format).jpegData(
            withCompressionQuality: 0.5
        ) { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 6000, height: 3000))
        }.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let item = MediaItem(url: url.absoluteString, thumbnailUrl: nil, alt: nil, width: 6000, height: 3000)
        let host = RendererViewHost(FullScreenImageView(mediaItem: item, allMedia: [item]))
        defer { host.close() }
        let scrollView = try await host.firstSubview(ofType: ZoomingImageScrollView.self, where: { $0.image != nil })
        let image = try #require(scrollView.image)
        report("viewer decoded pixels", "\(image.size.width * image.scale) x \(image.size.height * image.scale)")
        #expect(image.size.width * image.scale == 4096)
        #expect(image.size.height * image.scale == 2048)
    }
}
