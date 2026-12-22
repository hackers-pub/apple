@testable import HackersPub
import Testing
import UIKit

@MainActor
struct ZoomingImageScrollViewTests {
    private func makeScrollView(imageSize: CGSize = CGSize(width: 2000, height: 1000)) -> ZoomingImageScrollView {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let scrollView = ZoomingImageScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        scrollView.image = UIGraphicsImageRenderer(size: imageSize, format: format).image { _ in }
        scrollView.layoutIfNeeded()
        return scrollView
    }

    @Test
    func imageIsFittedAndCenteredWithNothingToScroll() {
        let scrollView = makeScrollView()

        #expect(scrollView.contentSize == CGSize(width: 400, height: 200))
        #expect(scrollView.contentInset.top == 300)
        #expect(scrollView.contentOffset == CGPoint(x: 0, y: -300))
        #expect(scrollView.maximumZoomScale >= 4)
    }

    @Test
    func doubleTapZoomsAroundThePointAndBack() {
        let scrollView = makeScrollView()

        scrollView.toggleZoom(at: CGPoint(x: 300, y: 100), animated: false)
        scrollView.layoutIfNeeded()
        #expect(scrollView.zoomScale == 3)
        // The tapped point, 900 points into the zoomed image, is in the middle.
        #expect(abs(scrollView.contentOffset.x + 200 - 900) < 1)

        scrollView.toggleZoom(at: .zero, animated: false)
        #expect(scrollView.zoomScale == 1)
    }

    @Test
    func aNewSizeFitsTheImageAgain() {
        let scrollView = makeScrollView()
        scrollView.toggleZoom(at: CGPoint(x: 200, y: 100), animated: false)

        scrollView.frame = CGRect(x: 0, y: 0, width: 800, height: 400)
        scrollView.layoutIfNeeded()

        #expect(scrollView.zoomScale == 1)
        #expect(scrollView.contentSize == CGSize(width: 800, height: 400))
        #expect(scrollView.contentInset == .zero)
    }

    @Test
    func voiceOverCanZoom() {
        let scrollView = makeScrollView()

        #expect(scrollView.accessibilityTraits.contains(.supportsZoom))
        #expect(!scrollView.accessibilityZoomOut(at: .zero))
        #expect(scrollView.accessibilityZoomIn(at: CGPoint(x: 200, y: 400)))
        #expect(scrollView.zoomScale > 1)
        #expect(scrollView.accessibilityZoomOut(at: .zero))
    }
}
