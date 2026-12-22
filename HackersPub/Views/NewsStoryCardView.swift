import SwiftUI

struct NewsStoryCardView: View {
    let story: NewsStoryEdge.Node
    let isModerator: Bool
    let writeNote: (() -> Void)?
    let setPenalty: (HackersPub.NewsPenalty) -> Void

    @Environment(ExternalURLRouter.self) private var externalURLRouter
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var host: String {
        NewsURL.host(from: story.url)
    }

    private var source: String {
        guard let siteName = story.siteName?.nilIfBlank, siteName != host else { return host }
        return "\(host) · \(siteName)"
    }

    /// Side by side, or stacked when large text needs the whole width.
    private var headerLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
    }

    private var footerLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 12))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button(action: openLink) {
                headerLayout {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(story.title?.nilIfBlank ?? host)
                            .font(.headline)

                        Text(source)
                            .font(.caption)
                            .foregroundStyle(.secondaryText)

                        if let description = story.description?.nilIfBlank {
                            Text(description)
                                .font(.subheadline)
                                .foregroundStyle(.secondaryText)
                                .lineLimit(2)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if let image = story.image {
                        NewsStoryImage(url: image.url, alt: image.alt, height: 72)
                            .frame(width: 72)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            footerLayout {
                NavigationLink(value: NavigationDestination.newsStory(id: story.uuid)) {
                    Label(
                        L10nPlural.string("news.opinions.count", story.discussionCount),
                        systemImage: "bubble.left.and.bubble.right"
                    )
                    .minimumHitTarget()
                }
                .buttonStyle(.borderless)

                if let latestActivity = story.latestActivity {
                    Text(String(
                        format: NSLocalizedString("news.lastActive", comment: "News last active"),
                        DateFormatHelper.relativeTime(from: latestActivity)
                    ))
                    .foregroundStyle(.secondaryText)
                }

                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }

                HStack(spacing: 0) {
                    if let writeNote {
                        Button(action: writeNote) {
                            Label(
                                NSLocalizedString("news.composeLink", comment: "Write a note with the news link"),
                                systemImage: "square.and.pencil"
                            )
                            .labelStyle(.iconOnly)
                            .minimumHitTarget()
                        }
                        .buttonStyle(.borderless)
                    }

                    if isModerator {
                        NewsModerationMenu(setPenalty: setPenalty)
                    }
                }
            }
            .font(.caption)
        }
        .padding(.horizontal)
        .padding(.top)
        .padding(.bottom, 4)
    }

    private func openLink() {
        guard let url = NewsExternalURLPolicy.allowedURL(from: story.url) else { return }
        externalURLRouter.open(url)
    }
}
