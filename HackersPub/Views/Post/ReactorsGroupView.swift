import Kingfisher
import SwiftUI

/// One reaction and the people who used it.
struct ReactorsGroupView: View {
    let reaction: ReactionGroupInfo
    let onReactorSelected: (String) -> Void

    @Environment(\.displayScale) private var displayScale
    @ScaledMetric(relativeTo: .title3) private var iconSize = 28.0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                icon

                Text(reaction.totalCount, format: .number)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isHeader)
            .accessibilityLabel(String(format: ReactionL10n.reactedWithFormat, reaction.emoji))
            .accessibilityValue(reaction.totalCount.formatted())

            if reaction.reactors.isEmpty {
                Text(NSLocalizedString("reaction.reactors.notLoaded", comment: "Reactors unavailable message"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(reaction.reactors) { reactor in
                        VStack(spacing: 0) {
                            Button {
                                onReactorSelected(reactor.handle)
                            } label: {
                                ActorRow(
                                    name: reactor.name,
                                    handle: reactor.handle,
                                    avatarUrl: reactor.avatarUrl,
                                    avatarSize: 34,
                                    lineLimit: 1
                                )
                                .padding(.vertical, 8)
                            }
                            .buttonStyle(.plain)

                            if reactor.id != reaction.reactors.last?.id {
                                Divider()
                                    .padding(.leading, 46)
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
        }
        .background(Color.gray.opacity(0.08))
        .clipShape(.rect(cornerRadius: 8))
    }

    @ViewBuilder
    private var icon: some View {
        if let customEmojiUrl = reaction.customEmojiUrl, let url = URL(string: customEmojiUrl) {
            KFImage(url)
                .placeholder {
                    Text(reaction.emoji)
                        .font(.title3)
                }
                .downsampled(toPoints: CGSize(width: iconSize, height: iconSize), scale: displayScale)
                .resizable()
                .scaledToFit()
                .frame(width: iconSize, height: iconSize)
        } else {
            Text(reaction.emoji)
                .font(.title3)
        }
    }
}
