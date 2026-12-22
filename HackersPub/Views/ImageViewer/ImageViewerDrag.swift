import CoreGraphics

/// A vertical drag on a picture that is not zoomed in. It moves the picture away and closes the viewer.
enum ImageViewerDrag: Equatable {
    case moved(CGFloat)
    case ended(translation: CGFloat, velocity: CGFloat)

    /// Whether a drag that ends like this closes the viewer. A flick counts as far as it would have gone.
    static func closes(translation: CGFloat, velocity: CGFloat, height: CGFloat) -> Bool {
        let landing = translation + velocity * 0.15
        return landing * translation > 0 && abs(landing) > height / 5
    }

    /// How much of the black behind the picture is left.
    static func backgroundOpacity(translation: CGFloat, height: CGFloat) -> Double {
        guard height > 0 else { return 1 }
        return max(0, 1 - abs(translation) / (height / 2))
    }
}
