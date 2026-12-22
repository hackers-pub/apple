import SwiftUI
import UIKit

struct ZoomableImageView: UIViewRepresentable {
    let image: UIImage
    let accessibilityText: String
    /// A page that is no longer shown returns to its fitted size.
    let isCurrent: Bool
    let onDrag: (ImageViewerDrag) -> Void

    func makeUIView(context _: Context) -> ZoomingImageScrollView {
        ZoomingImageScrollView()
    }

    func updateUIView(_ scrollView: ZoomingImageScrollView, context _: Context) {
        if scrollView.image !== image {
            scrollView.image = image
        }
        scrollView.accessibilityLabel = accessibilityText
        scrollView.onDrag = onDrag
        if !isCurrent {
            scrollView.zoomScale = scrollView.minimumZoomScale
        }
    }
}

/// Fits an image and lets people pinch or double-tap to zoom around a point. Dragging the fitted image up or
/// down is reported to the viewer.
final class ZoomingImageScrollView: UIScrollView, UIScrollViewDelegate {
    private static let doubleTapScale: CGFloat = 3

    private let imageView = UIImageView()
    private let dragRecognizer = UIPanGestureRecognizer()
    private var fittedBoundsSize = CGSize.zero
    var onDrag: ((ImageViewerDrag) -> Void)?

    var image: UIImage? {
        didSet {
            imageView.image = image
            fittedBoundsSize = .zero
            setNeedsLayout()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        decelerationRate = .fast
        addSubview(imageView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)

        dragRecognizer.addTarget(self, action: #selector(handleDrag))
        dragRecognizer.maximumNumberOfTouches = 1
        addGestureRecognizer(dragRecognizer)

        isAccessibilityElement = true
        accessibilityTraits = [.image, .supportsZoom]
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != fittedBoundsSize {
            fitImage()
        }
        centerImage()
    }

    func viewForZooming(in _: UIScrollView) -> UIView? {
        imageView
    }

    func scrollViewDidZoom(_: UIScrollView) {
        centerImage()
    }

    /// Zooms in around `point`, given in the image's coordinates, or back out
    /// when already zoomed.
    func toggleZoom(at point: CGPoint, animated: Bool) {
        guard zoomScale <= minimumZoomScale else {
            setZoomScale(minimumZoomScale, animated: animated)
            return
        }
        let scale = min(Self.doubleTapScale, maximumZoomScale)
        let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
        zoom(
            to: CGRect(origin: CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2), size: size),
            animated: animated
        )
    }

    override func accessibilityZoomIn(at point: CGPoint) -> Bool {
        guard zoomScale < maximumZoomScale else { return false }
        if zoomScale <= minimumZoomScale {
            toggleZoom(at: imageView.convert(point, from: nil), animated: false)
        } else {
            setZoomScale(min(zoomScale * 1.5, maximumZoomScale), animated: false)
        }
        return true
    }

    override func accessibilityZoomOut(at _: CGPoint) -> Bool {
        guard zoomScale > minimumZoomScale else { return false }
        setZoomScale(max(zoomScale / 1.5, minimumZoomScale), animated: false)
        return true
    }

    /// Sideways drags are left to the pager, and a zoomed image scrolls instead.
    override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard recognizer === dragRecognizer else { return super.gestureRecognizerShouldBegin(recognizer) }
        let velocity = dragRecognizer.velocity(in: nil)
        return zoomScale <= minimumZoomScale && abs(velocity.y) > abs(velocity.x)
    }

    @objc
    private func handleDrag() {
        // In the window, because the viewer moves this view along.
        let translation = dragRecognizer.translation(in: nil).y
        switch dragRecognizer.state {
        case .began, .changed:
            onDrag?(.moved(translation))
        case .ended:
            onDrag?(.ended(translation: translation, velocity: dragRecognizer.velocity(in: nil).y))
        case .cancelled, .failed:
            onDrag?(.ended(translation: 0, velocity: 0))
        default:
            break
        }
    }

    @objc
    private func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
        toggleZoom(at: recognizer.location(in: imageView), animated: !UIAccessibility.isReduceMotionEnabled)
    }

    private func fitImage() {
        guard let image, image.size.width > 0, image.size.height > 0, bounds.width > 0, bounds.height > 0 else {
            return
        }
        fittedBoundsSize = bounds.size
        minimumZoomScale = 1
        zoomScale = 1

        let scale = min(bounds.width / image.size.width, bounds.height / image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        imageView.frame = CGRect(origin: .zero, size: size)
        contentSize = size
        // Far enough to show one image pixel per screen pixel, and at least 4×.
        let pixelWidth = image.size.width * image.scale
        maximumZoomScale = max(4, pixelWidth / (size.width * traitCollection.displayScale))
        centerImage()
        contentOffset = CGPoint(x: -contentInset.left, y: -contentInset.top)
    }

    private func centerImage() {
        let horizontal = max(0, (bounds.width - contentSize.width) / 2)
        let vertical = max(0, (bounds.height - contentSize.height) / 2)
        let inset = UIEdgeInsets(top: vertical, left: horizontal, bottom: vertical, right: horizontal)
        if contentInset != inset {
            contentInset = inset
        }
    }
}
