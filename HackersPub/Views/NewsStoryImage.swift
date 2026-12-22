import Kingfisher
import SwiftUI

/// The picture of a news story, cropped to fill the offered width.
struct NewsStoryImage: View {
    let url: String
    let alt: String?
    let height: CGFloat
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        // The crop hides the overflow of a wide picture; link previews are
        // about twice as wide as they are tall.
        KFImage(URL(string: url))
            .placeholder {
                Rectangle()
                    .fill(.quaternary)
            }
            .downsampled(toPoints: CGSize(width: height * 2, height: height * 2), scale: displayScale)
            .cancelOnDisappear(true)
            .resizable()
            .scaledToFill()
            .frame(minWidth: 0, maxWidth: .infinity)
            .frame(height: height)
            .clipShape(.rect(cornerRadius: 8))
            .accessibilityLabel(alt ?? "")
            .accessibilityHidden(alt?.nilIfBlank == nil)
    }
}
