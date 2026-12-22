import SwiftUI

/// One reaction and the people who used it.
struct ReactorsGroupView: View {
    let group: ReactionGroupInfo
    let isLoadingMore: Bool
    let pageError: UserFacingError?
    let loadMore: () -> Void
    let onReactorSelected: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ReactionIcon(reaction: group.reaction)

                Text(group.totalCount, format: .number)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isHeader)
            .accessibilityLabel(title)
            .accessibilityValue(group.totalCount.formatted())

            if group.reactors.isEmpty {
                Text(NSLocalizedString("reaction.reactors.notLoaded", comment: "Reactors unavailable message"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(group.reactors) { reactor in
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

                            if reactor.id != group.reactors.last?.id {
                                Divider()
                                    .padding(.leading, 46)
                            }
                        }
                    }

                    if group.nextCursor != nil {
                        footer
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
        }
        .background(Color.gray.opacity(0.08))
        .clipShape(.rect(cornerRadius: 8))
    }

    /// A button, because several groups in one list cannot all load at its end.
    private var footer: some View {
        VStack(spacing: 4) {
            if let pageError {
                Text(pageError.localizedDescription)
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    .multilineTextAlignment(.center)
            }
            Button(action: loadMore) {
                Text(
                    pageError == nil
                        ? NSLocalizedString("paging.loadMore", comment: "Load the next page")
                        : PostL10n.retry
                )
                .opacity(isLoadingMore ? 0 : 1)
                .overlay {
                    if isLoadingMore {
                        ProgressView()
                    }
                }
                .minimumHitTarget()
            }
            .disabled(isLoadingMore)
            .accessibilityHint(title)
        }
        .frame(maxWidth: .infinity)
    }

    private var title: String {
        String(format: ReactionL10n.reactedWithFormat, group.reaction.name)
    }
}
