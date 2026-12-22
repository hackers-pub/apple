import Foundation
@testable import HackersPub
import SwiftUI
import Testing
import UIKit

@Suite("Actor name formatter")
struct ActorNameFormatterTests {
    @Test("Names become plain text", arguments: [
        ("O&#39;Brien", nil as String?, "O'Brien"),
        ("<b>Ann</b> &amp; Bo &#x1F600;", nil, "Ann & Bo 😀"),
        ("Cat <img src=\"x\" alt=\":cat:\" style=\"height:1em\">", nil, "Cat :cat:"),
        ("&amp;lt;b&amp;gt;", nil, "&lt;b&gt;"),
        ("ignored", "Raw <Name> &amp;", "Raw <Name> &amp;"),
        ("Name", "  ", "Name"),
        ("<span></span>", nil, "@ann@example.com"),
        ("&bogus; &#0;", nil, "&bogus; &#0;")
    ])
    func plain(name: String, rawName: String?, expected: String) {
        #expect(ActorNameFormatter.plain(name: name, rawName: rawName, handle: "@ann@example.com") == expected)
    }

    @Test("The handle stands in for a missing name")
    func handleFallback() {
        #expect(ActorNameFormatter.plain(name: nil, rawName: nil, handle: "@ann") == "@ann")
    }
}

@MainActor
@Suite("Shared view pieces")
struct SharedViewPiecesTests {
    @Test("Revealing one post does not reveal the next, nor the same one later")
    func revealState() {
        var state = SensitiveRevealState<String>()
        #expect(!state.isRevealed("a"))
        state.toggle("a")
        #expect(state.isRevealed("a"))
        #expect(!state.isRevealed("b"))
        state.contentChanged()
        #expect(!state.isRevealed("a"))
        state.toggle("a")
        state.toggle("a")
        #expect(!state.isRevealed("a"))
    }

    @Test("Gated content is not built into the view tree", arguments: [true, false])
    func gate(isSensitive: Bool) async throws {
        var didAppear = false
        let view = SensitiveContentGate(
            isSensitive: isSensitive,
            summary: "Spoiler",
            kind: .media,
            contentID: "post"
        ) {
            Color.red.frame(width: 10, height: 10).onAppear { didAppear = true }
        }
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        for _ in 0 ..< 50 where !didAppear {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(didAppear == !isSensitive)
    }

    @Test("Secondary text has a contrast of at least 4.5 on every system background")
    func secondaryTextContrast() throws {
        let color = try #require(UIColor(named: "SecondaryText"))
        let backgrounds: [UIColor] = [
            .systemBackground, .secondarySystemBackground, .tertiarySystemBackground, .systemGroupedBackground
        ]
        for style in [UIUserInterfaceStyle.light, .dark] {
            for contrast in [UIAccessibilityContrast.normal, .high] {
                let traits = UITraitCollection { traits in
                    traits.userInterfaceStyle = style
                    traits.accessibilityContrast = contrast
                }
                for background in backgrounds {
                    let ratio = Self.contrast(
                        color.resolvedColor(with: traits),
                        background.resolvedColor(with: traits)
                    )
                    #expect(ratio >= 4.5)
                }
            }
        }
    }

    private static func contrast(_ first: UIColor, _ second: UIColor) -> Double {
        let values = [luminance(first), luminance(second)].sorted()
        return (values[1] + 0.05) / (values[0] + 0.05)
    }

    private static func luminance(_ color: UIColor) -> Double {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: nil)
        func linear(_ value: CGFloat) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    @Test("The cached account survives being stored")
    func cachedIdentity() throws {
        let identity = CachedAccountIdentity(
            id: "id",
            uuid: "uuid",
            username: "ann",
            handle: "@ann@hackers.pub",
            avatarURL: URL(string: "https://example.com/a.webp")
        )
        let data = try JSONEncoder().encode(identity)
        #expect(try JSONDecoder().decode(CachedAccountIdentity.self, from: data) == identity)
    }
}
