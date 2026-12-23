import Foundation
import struct Markdown.Document
import struct Markdown.HTMLFormatter

/// Where the images of an article are stored, by the key its Markdown uses: `hp-medium:KEY`.
/// Only the server resolves keys, so the preview needs this to show them.
struct ArticleMediumURLs: Codable, Equatable, Sendable {
    private(set) var urls: [String: String] = [:]

    mutating func record(_ url: String, forKey key: String) {
        urls[key] = url
    }

    mutating func merge(_ other: ArticleMediumURLs) {
        urls.merge(other.urls) { _, new in new }
    }

    /// Learns the addresses of images already in an article. The server's HTML holds the same images
    /// as the Markdown in the same order, with keys replaced. Learns nothing when the two do not match.
    mutating func learn(fromMarkdown markdown: String, renderedHTML: String) {
        guard !ArticleDraftWorkflow.mediumKeys(in: markdown).isEmpty else { return }
        let sources = Self.imageSources(in: HTMLFormatter.format(Document(parsing: markdown)))
        let rendered = Self.imageSources(in: renderedHTML)
        guard sources.count == rendered.count else { return }

        for (source, url) in zip(sources, rendered) {
            // The server draws a `data:` placeholder for an image it does not have.
            guard source.hasPrefix(Self.scheme), url.hasPrefix("http") else { continue }
            record(url, forKey: String(source.dropFirst(Self.scheme.count)))
        }
    }

    /// The article as HTML with every known image in place.
    func html(fromMarkdown markdown: String) -> String {
        HTMLFormatter.format(Document(parsing: markdown))
            .replacing(#/(src|href)="hp-medium:([A-Za-z0-9._:/\-]+)"/#) { match in
                guard let url = urls[String(match.output.2)] else { return String(match.output.0) }
                return "\(match.output.1)=\"\(Self.escaped(url))\""
            }
    }

    private static let scheme = "hp-medium:"

    private static func imageSources(in html: String) -> [String] {
        html.matches(of: #/<img\b[^>]*?\ssrc="([^"]*)"[^>]*>/#).compactMap { match in
            // Custom emoji are images too, but only the server draws them. They are one line high.
            guard !match.output.0.contains("1em") else { return nil }
            return String(match.output.1).replacing("&amp;", with: "&")
        }
    }

    private static func escaped(_ url: String) -> String {
        url.replacing("&", with: "&amp;").replacing("\"", with: "&quot;")
    }
}
