@testable import HackersPub
import SwiftUI
import Testing
import UIKit

@MainActor
@Observable
private final class HeightRecorder {
    @ObservationIgnored var height: CGFloat = 0
}

/// Like a display name, whose text is rendered again some time after the text
/// size changed.
private struct LateText: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var renderedSize = DynamicTypeSize.large

    var body: some View {
        Color.red
            .frame(height: renderedSize == .accessibility5 ? 90 : 20)
            .task(id: dynamicTypeSize) {
                try? await Task.sleep(for: .milliseconds(50))
                renderedSize = dynamicTypeSize
            }
    }
}

private struct Host<Content: View>: View {
    let recorder: HeightRecorder
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack {
                content
                    .uiContextMenu(makeConfiguration: { _ in nil })
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { recorder.height = $0 }
            }
        }
    }
}

@MainActor
@Suite("Context menu container", .serialized)
struct PostContextMenuContainerTests {
    /// Shows the content, enlarges the text and returns the heights before and after.
    private func heights(of content: some View, until isExpected: (CGFloat) -> Bool) async throws -> (CGFloat, CGFloat) {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let recorder = HeightRecorder()
        let controller = UIHostingController(rootView: Host(recorder: recorder) { content })
        let window = UIWindow(windowScene: scene)
        window.traitOverrides.preferredContentSizeCategory = .large
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }

        try await settle { recorder.height > 0 }
        let before = recorder.height
        window.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        try await settle { isExpected(recorder.height) }
        return (before, recorder.height)
    }

    private func settle(until condition: () -> Bool) async throws {
        for _ in 0 ..< 200 where !condition() {
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    @Test("Text keeps its full height when the text size changes")
    func text() async throws {
        let expected = UIFont.preferredFont(
            forTextStyle: .headline,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
        ).lineHeight
        let (before, after) = try await heights(of: Text(verbatim: "Ada").font(.headline)) { $0 >= expected - 1 }
        #expect(before < expected / 1.5)
        #expect(after >= expected - 1)
    }

    @Test("Content that is rendered later keeps its full height too")
    func lateContent() async throws {
        let (before, after) = try await heights(of: LateText()) { $0 == 90 }
        #expect(before == 20)
        #expect(after == 90)
    }
}
