import SwiftUI

struct NewsStoryHeaderView: View {
    let story: NewsStoryDetail

    private var host: String {
        NewsURL.host(from: story.url)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let image = story.image {
                NewsStoryImage(url: image.url, alt: image.alt, height: 180)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(host)
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                    .textCase(.uppercase)

                Text(story.title?.nilIfBlank ?? host)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)

                if let description = story.description?.nilIfBlank {
                    Text(description)
                        .font(.subheadline)
                        .foregroundStyle(.secondaryText)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Label(
                    L10nPlural.string("news.opinions.count", story.discussionCount),
                    systemImage: "bubble.left.and.bubble.right"
                )

                if let latestActivity = story.latestActivity {
                    Label(
                        String(
                            format: NSLocalizedString("news.lastActive", comment: "News last active"),
                            DateFormatHelper.relativeTime(from: latestActivity)
                        ),
                        systemImage: "clock"
                    )
                }

                if let firstShared = story.firstShared {
                    Label(
                        String(
                            format: NSLocalizedString("news.firstShared", comment: "News first shared"),
                            DateFormatHelper.relativeTime(from: firstShared)
                        ),
                        systemImage: "calendar"
                    )
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { sources }
                    VStack(alignment: .leading, spacing: 4) { sources }
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var sources: some View {
        let counts = story.sourceBreakdown
        if counts.local > 0 {
            Text(L10nPlural.string("news.source.local", counts.local))
        }
        if counts.remote > 0 {
            Text(L10nPlural.string("news.source.remote", counts.remote))
        }
        if counts.bluesky > 0 {
            Text(L10nPlural.string("news.source.bluesky", counts.bluesky))
        }
    }
}
