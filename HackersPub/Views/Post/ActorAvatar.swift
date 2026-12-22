import Kingfisher
import SwiftUI

/// A round avatar. It has no accessibility label, because a name or handle
/// always stands next to it.
struct ActorAvatar: View {
    let url: String
    let size: CGFloat
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        KFImage(URL(string: url))
            .placeholder {
                Color.gray.opacity(0.2)
            }
            .downsampled(toPoints: CGSize(width: size, height: size), scale: displayScale)
            .cancelOnDisappear(true)
            .resizable()
            .scaledToFill()
            .frame(width: size, height: size)
            .clipShape(.circle)
            .accessibilityHidden(true)
    }
}
