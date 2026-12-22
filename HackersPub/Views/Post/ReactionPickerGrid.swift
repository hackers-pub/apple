import SwiftUI

/// The reactions that the viewer can add or remove.
struct ReactionPickerGrid: View {
    /// Keyed by emoji.
    let groups: [String: ReactionGroupSnapshot]
    let isDisabled: Bool
    let toggle: (String) -> Void

    @ScaledMetric(relativeTo: .title3) private var minimumWidth = 44.0

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minimumWidth), spacing: 8)], spacing: 8) {
            ForEach(supportedReactionEmojis, id: \.self) { emoji in
                ReactionEmojiButton(
                    emoji: emoji,
                    count: groups[emoji]?.totalCount ?? 0,
                    isSelected: groups[emoji]?.viewerHasReacted == true,
                    isDisabled: isDisabled
                ) {
                    toggle(emoji)
                }
            }
        }
    }
}
