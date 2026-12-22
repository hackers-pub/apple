import SwiftUI

/// The reactions that the viewer can add or remove.
struct ReactionPickerGrid: View {
    /// The reactions that the post has.
    let groups: [ReactionGroupSnapshot]
    let isDisabled: Bool
    let toggle: (ReactionIdentity) -> Void

    @ScaledMetric(relativeTo: .title3) private var minimumWidth = 44.0

    var body: some View {
        let standardGroups = ReactionGroupIndex.standardGroupsByEmoji(groups)

        LazyVGrid(columns: [GridItem(.adaptive(minimum: minimumWidth), spacing: 8)], spacing: 8) {
            ForEach(supportedReactionEmojis, id: \.self) { emoji in
                ReactionEmojiButton(
                    reaction: .unicode(emoji),
                    count: standardGroups[emoji]?.totalCount ?? 0,
                    isSelected: standardGroups[emoji]?.viewerHasReacted == true,
                    isDisabled: isDisabled,
                    toggle: toggle
                )
            }
            ForEach(ReactionGroupIndex.otherGroups(in: groups)) { group in
                if let reaction = group.reaction {
                    ReactionEmojiButton(
                        reaction: reaction,
                        count: group.totalCount,
                        isSelected: group.viewerHasReacted,
                        isDisabled: isDisabled,
                        toggle: toggle
                    )
                }
            }
        }
    }
}
