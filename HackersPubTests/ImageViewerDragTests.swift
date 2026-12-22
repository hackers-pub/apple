@testable import HackersPub
import Testing
import UIKit

@MainActor
struct ImageViewerDragTests {
    @Test(arguments: [
        (300.0, 0.0, true), (-300.0, 0.0, true),
        (60.0, 1500.0, true), (-60.0, -1500.0, true),
        (60.0, 0.0, false), (-60.0, -100.0, false),
        // Thrown back towards the middle.
        (300.0, -3000.0, false), (0.0, 0.0, false)
    ])
    func farOrFastDragCloses(translation: Double, velocity: Double, closes: Bool) {
        #expect(ImageViewerDrag.closes(translation: translation, velocity: velocity, height: 800) == closes)
    }

    @Test
    func backgroundFadesWithTheDistance() {
        #expect(ImageViewerDrag.backgroundOpacity(translation: 0, height: 800) == 1)
        #expect(ImageViewerDrag.backgroundOpacity(translation: -200, height: 800) == 0.5)
        #expect(ImageViewerDrag.backgroundOpacity(translation: 900, height: 800) == 0)
        #expect(ImageViewerDrag.backgroundOpacity(translation: 10, height: 0) == 1)
    }
}
