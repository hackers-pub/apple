import SwiftUI

struct ReactionEmojiButton: View {
    let reaction: ReactionIdentity
    let count: Int
    let isSelected: Bool
    let isDisabled: Bool
    let toggle: (ReactionIdentity) -> Void

    var body: some View {
        Button {
            toggle(reaction)
        } label: {
            VStack(spacing: 3) {
                ReactionIcon(reaction: reaction)

                Text(count, format: .number)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(isSelected ? Color.accentColor.opacity(0.18) : Color.gray.opacity(0.08))
            .clipShape(.rect(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.55 : 1)
        .accessibilityLabel(
            String(format: isSelected ? ReactionL10n.removeFormat : ReactionL10n.addFormat, reaction.name)
        )
        .accessibilityValue(count.formatted())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
