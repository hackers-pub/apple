import Kingfisher
import SwiftUI

/// An emoji, or the image of a custom one.
struct ReactionIcon: View {
    let reaction: ReactionIdentity

    @Environment(\.displayScale) private var displayScale
    @ScaledMetric(relativeTo: .title3) private var size = 28.0

    var body: some View {
        if case let .custom(_, _, imageURL?) = reaction {
            KFImage(imageURL)
                .placeholder {
                    Text(reaction.name)
                        .font(.title3)
                        .lineLimit(1)
                }
                .downsampled(toPoints: CGSize(width: size, height: size), scale: displayScale)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            Text(reaction.name)
                .font(.title3)
                .lineLimit(1)
        }
    }
}
