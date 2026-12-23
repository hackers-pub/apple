import SwiftUI

/// An account in a list of people who shared or reacted.
struct ActorRow: View {
    /// HTML, as the server sends it.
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
                if plainName != handle {
                    ActorNameText(name: name, handle: handle)
                        .font(.subheadline)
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

    private var plainName: String {
        ActorNameFormatter.plain(name: name, rawName: nil, handle: handle)
    }
}
