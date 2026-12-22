import Kingfisher
import SwiftUI

extension View {
    /// Grows the tappable area to at least 44 × 44 points. Apply it to a button's
    /// label, not to the button, so that the added area reacts to taps.
    func minimumHitTarget() -> some View {
        frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
    }

    func appNavigationDestinations() -> some View {
        navigationDestination(for: NavigationDestination.self) { destination in
            switch destination {
            case let .profile(handle):
                ActorProfileViewWrapper(handle: handle)
            case let .post(id):
                PostDetailView(postId: id)
            case let .newsStory(id):
                NewsStoryDetailView(storyId: id)
            case .bookmarks:
                PushedBookmarksView()
            }
        }
    }
}

extension KFImage {
    /// Decodes the image no larger than it is displayed. The longer edge of the
    /// image is fitted to the longer edge of `size`, so for an image that fills
    /// its frame pass a size that covers the crop.
    ///
    /// The original stays in the disk cache, so other sizes need no download.
    func downsampled(toPoints size: CGSize, scale: CGFloat) -> KFImage {
        guard size.width >= 1, size.height >= 1, size.width.isFinite, size.height.isFinite else {
            return self
        }
        return downsampling(size: size)
            .scaleFactor(scale)
            .cacheOriginalImage()
    }
}
