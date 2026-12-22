import SwiftUI

/// Remembers which content the reader chose to see. The choice ends when other
/// content takes its place.
struct SensitiveRevealState<ID: Hashable>: Equatable {
    private var revealedID: ID?

    func isRevealed(_ id: ID) -> Bool {
        revealedID == id
    }

    mutating func toggle(_ id: ID) {
        revealedID = isRevealed(id) ? nil : id
    }

    mutating func contentChanged() {
        revealedID = nil
    }
}

/// Hides sensitive content behind the author's warning until the reader asks for
/// it. Hidden content is not in the view tree, so its media is not loaded.
struct SensitiveContentGate<ID: Hashable, Content: View>: View {
    enum Kind {
        case post
        case media
    }

    private let isSensitive: Bool
    private let summary: String?
    private let kind: Kind
    private let contentID: ID
    private let content: Content

    @State private var reveal = SensitiveRevealState<ID>()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `contentID` is the post's ID. Changing it hides the content again.
    init(
        isSensitive: Bool,
        summary: String?,
        kind: Kind,
        contentID: ID,
        @ViewBuilder content: () -> Content
    ) {
        self.isSensitive = isSensitive
        self.summary = summary?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.kind = kind
        self.contentID = contentID
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isSensitive {
                warning
            }
            if !isSensitive || reveal.isRevealed(contentID) {
                content
                    .transition(.opacity)
            }
        }
        .onChange(of: contentID) {
            reveal.contentChanged()
        }
    }

    private var warning: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: "eye.slash")
                .font(.subheadline.bold())
            if let summary, !summary.isEmpty {
                Text(verbatim: summary)
                    .font(.body)
            }
            Button(action: toggle) {
                Text(buttonTitle)
                    .minimumHitTarget()
            }
            .buttonStyle(.borderless)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private var title: String {
        switch kind {
        case .post: NSLocalizedString("sensitive.post.title", comment: "Hidden post heading")
        case .media: NSLocalizedString("sensitive.media.title", comment: "Hidden media heading")
        }
    }

    private var buttonTitle: String {
        switch (kind, reveal.isRevealed(contentID)) {
        case (.post, false): NSLocalizedString("sensitive.post.show", comment: "Show hidden post")
        case (.post, true): NSLocalizedString("sensitive.post.hide", comment: "Hide sensitive post")
        case (.media, false): NSLocalizedString("sensitive.media.show", comment: "Show hidden media")
        case (.media, true): NSLocalizedString("sensitive.media.hide", comment: "Hide sensitive media")
        }
    }

    private func toggle() {
        withAnimation(reduceMotion ? nil : .default) {
            reveal.toggle(contentID)
        }
    }
}
