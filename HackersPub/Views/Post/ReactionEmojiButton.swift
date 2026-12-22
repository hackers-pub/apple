import SwiftUI

struct ReactionEmojiButton: View {
    let emoji: String
    let count: Int
    let isSelected: Bool
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Text(emoji)
                    .font(.title3)

                Text(count, format: .number)
                    .font(.caption2)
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
            String(format: isSelected ? ReactionL10n.removeFormat : ReactionL10n.addFormat, emoji)
        )
        .accessibilityValue(count.formatted())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
