import SwiftUI

/// An account in a list of people who shared or reacted.
struct ActorRow: View {
    let name: String?
    let handle: String
    let avatarUrl: String
    let avatarSize: CGFloat
    var nameWeight: Font.Weight?
    var lineLimit: Int?

    var body: some View {
        HStack(spacing: 12) {
            ActorAvatar(url: avatarUrl, size: avatarSize)

            VStack(alignment: .leading, spacing: 2) {
                if let name {
                    HTMLTextView(html: name, font: .subheadline)
                        .fontWeight(nameWeight)
                }
                Text(handle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(lineLimit)

            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }
}
