@testable import HackersPub
import SwiftUI
import Testing
import UIKit

struct FeedAnchorScrollViewInsetTests {
    @Test("SOC-13: a mounted position command under a top inset survives a later unrelated view update")
    @MainActor
    func mountedPositionCommandHonorsAdjustedTopInset() async throws {
        // SwiftUI's top-anchored id placement of post-5 overshoots the adjusted bottom range
        // (offset 322 > 281), so the initial anchor is restored by an exact position command
        // issued from an out-of-range offset.
        let anchorOffset: CGFloat = 65
        let fixture = MountedFeedAnchorFixture(
            contentTopInset: 24,
            contentBottomInset: 34,
            initialViewport: FeedViewportSnapshot(
                visibleAnchors: [FeedViewportAnchor(id: "post-5", offset: anchorOffset)],
                isAtTop: false
            )
        )
        defer { fixture.dismantle() }
        let model = fixture.model
        let scrollView = try await fixture.waitForScrollView()
        let expectedOffsetY = await awaitInitialAnchorPositionCommand(
            model: model,
            scrollView: scrollView,
            anchorID: "post-5",
            anchorOffset: anchorOffset
        )

        // An unrelated update of the hosting view must not re-resolve the applied `y` target
        // as a raw content offset. Flush that update synchronously so the check does not
        // depend on when SwiftUI would otherwise render it.
        model.rows = model.rows
        fixture.controller.view.setNeedsLayout()
        fixture.controller.view.layoutIfNeeded()
        #expect(
            abs(scrollView.contentOffset.y - expectedOffsetY) < 1,
            "applied target moved during an unrelated update: offset=\(scrollView.contentOffset.y)"
        )
        await awaitNextDisplayFrame()
        await awaitNextDisplayFrame()
        #expect(
            abs(scrollView.contentOffset.y - expectedOffsetY) < 1,
            "applied target moved after an unrelated update: offset=\(scrollView.contentOffset.y)"
        )
    }
}

/// Waits for the initial anchor to be restored by a position command at the adjusted bottom
/// range and for the adapter to ingest the landed scroll metrics. Returns the landed offset.
@MainActor
private func awaitInitialAnchorPositionCommand(
    model: MountedFeedAnchorModel,
    scrollView: UIScrollView,
    anchorID: String,
    anchorOffset: CGFloat
) async -> CGFloat {
    let restored = await awaitMountedViewport(
        model,
        matching: { snapshot in
            model.observedCommandPhases.contains("position")
                && snapshot.visibleAnchors.contains {
                    $0.id == anchorID && abs($0.offset - anchorOffset) < 1
                }
        },
        trigger: {}
    )
    let diagnostics = model.latestDiagnostics?.description ?? "none"
    #expect(
        restored != nil,
        "position command missed: offset=\(scrollView.contentOffset.y) \(diagnostics)"
    )
    let anchorContentMinY = model.rows.prefix { $0.id != anchorID }.reduce(0) { $0 + $1.height }
    let expectedOffsetY = anchorContentMinY - anchorOffset
    let maximumOffsetY = scrollView.contentSize.height - scrollView.bounds.height
        + scrollView.adjustedContentInset.bottom
    #expect(abs(scrollView.adjustedContentInset.top - 24) < 0.5)
    #expect(abs(expectedOffsetY - maximumOffsetY) < 1)
    #expect(abs(scrollView.contentOffset.y - expectedOffsetY) < 1)

    // Wait until the adapter has ingested the scroll metrics for the landed offset; the
    // adapter reacts to those metrics before it reports them in its diagnostics.
    let ingested = await awaitMountedViewport(
        model,
        matching: { _ in
            abs((model.latestDiagnostics?.contentOffsetY ?? .infinity) - expectedOffsetY) < 0.5
        },
        trigger: {}
    )
    #expect(
        ingested != nil,
        "landed metrics were not ingested: \(model.latestDiagnostics?.description ?? "none")"
    )
    #expect(abs(scrollView.contentOffset.y - expectedOffsetY) < 1)
    return expectedOffsetY
}
