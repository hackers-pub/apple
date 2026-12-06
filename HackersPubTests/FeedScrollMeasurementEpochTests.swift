@testable import HackersPub
import Testing
import UIKit

struct FeedScrollMeasurementEpochTests {
    @Test("SOC-13: queued old-epoch row receive and remove callbacks cannot mutate a remounted buffer")
    @MainActor
    func queuedOldEpochCallbacksCannotMutateFreshRemountMeasurements() {
        let fixture = freshEpochMeasurementFixture()
        let buffer = fixture.buffer
        let owner = fixture.owner

        #expect(
            !buffer.acceptRowFrame(
                AnyHashable("post-2"),
                owner: owner,
                measurement: feedRowMeasurement(
                    frame: CGRect(x: 0, y: 150, width: 320, height: 113),
                    layoutRevision: 7,
                    measurementEpoch: 0,
                    appearanceGeneration: 1
                )
            )
        )
        #expect(
            !buffer.removeRowFrame(
                AnyHashable("post-2"),
                owner: owner,
                layoutRevision: 7,
                measurementEpoch: 0,
                appearanceGeneration: 1
            )
        )
        #expect(
            !buffer.acceptViewportFrame(
                CGRect(x: 0, y: 300, width: 320, height: 180),
                measurementEpoch: 0
            )
        )
        #expect(
            !buffer.acceptScrollMetrics(
                FeedScrollMetrics(
                    contentOffsetY: 203,
                    topInset: 24,
                    contentHeight: 1000,
                    viewportHeight: 180
                ),
                measurementEpoch: 0
            )
        )

        #expect(buffer.rowFrames["post-2"] == fixture.frame)
        #expect(buffer.isReadyForPendingRestoration)
    }

    @Test("SOC-13: a same-identity row appearance retires its old generation before accepting the next one")
    @MainActor
    func sameOwnerAppearanceGenerationRejectsLateReceiveAndRemove() {
        let fixture = sameOwnerAppearanceFixture()
        let buffer = fixture.buffer

        #expect(fixture.oldGeometry != fixture.newGeometry)
        #expect(
            !buffer.acceptRowFrame(
                AnyHashable("post-2"),
                owner: fixture.owner,
                measurement: feedRowMeasurement(
                    frame: fixture.oldFrame,
                    layoutRevision: 7,
                    appearanceGeneration: 1
                )
            )
        )
        #expect(
            !buffer.removeRowFrame(
                AnyHashable("post-2"),
                owner: fixture.owner,
                layoutRevision: 7,
                measurementEpoch: 0,
                appearanceGeneration: 1
            )
        )
        #expect(buffer.rowFrames["post-2"] == fixture.newFrame)
    }

    @Test("L20: retiring 1,000 rows caps inactive row measurements while preserving active rows and recent fencing")
    @MainActor
    func retiringOneThousandRowsCapsInactiveMeasurementsWhilePreservingActiveAndRecentFencing() throws {
        let buffer = FeedScrollMeasurementBuffer<String>(layoutRevision: 7)
        let activeCount = 3
        let totalRetiredRows = 1_000
        let maxInactive = FeedScrollMeasurementBuffer<String>.maxInactiveRowMeasurements

        var activeFrames: [String: CGRect] = [:]
        for index in 0..<activeCount {
            let rowID = "active-\(index)"
            let frame = CGRect(x: 0, y: CGFloat(index * 80), width: 320, height: 64)
            activeFrames[rowID] = frame
            #expect(
                buffer.acceptRowFrame(
                    AnyHashable(rowID),
                    owner: UUID(),
                    measurement: feedRowMeasurement(
                        frame: frame,
                        layoutRevision: 7,
                        appearanceGeneration: 1
                    )
                )
            )
        }

        var retiredOwners: [String: UUID] = [:]
        for index in 0..<totalRetiredRows {
            let rowID = "retired-\(index)"
            let owner = UUID()
            retiredOwners[rowID] = owner
            let frame = CGRect(x: 0, y: CGFloat((index + 10) * 80), width: 320, height: 64)
            #expect(
                buffer.acceptRowFrame(
                    AnyHashable(rowID),
                    owner: owner,
                    measurement: feedRowMeasurement(
                        frame: frame,
                        layoutRevision: 7,
                        appearanceGeneration: 1
                    )
                )
            )
            #expect(
                buffer.removeRowFrame(
                    AnyHashable(rowID),
                    owner: owner,
                    layoutRevision: 7,
                    measurementEpoch: 0,
                    appearanceGeneration: 1
                )
            )
        }

        #expect(buffer.inactiveRowMeasurementCount == maxInactive)
        #expect(buffer.trackedRowMeasurementCount == activeCount + maxInactive)

        for (rowID, frame) in activeFrames {
            #expect(buffer.rowFrames[rowID] == frame)
        }

        #expect(buffer.retiredOwnerCount(for: "retired-0") == 0)

        let recentBoundaryID = "retired-\(totalRetiredRows - maxInactive)"
        let mostRecentID = "retired-\(totalRetiredRows - 1)"
        for recentID in [recentBoundaryID, mostRecentID] {
            let owner = try #require(retiredOwners[recentID])
            #expect(buffer.retiredOwnerCount(for: recentID) == 1)
            #expect(
                !buffer.acceptRowFrame(
                    AnyHashable(recentID),
                    owner: owner,
                    measurement: feedRowMeasurement(
                        frame: CGRect(x: 0, y: 120, width: 320, height: 64),
                        layoutRevision: 7,
                        appearanceGeneration: 1
                    )
                )
            )
        }
    }

    @Test("L20: per-row retired generations cap inactive owners while preserving active and recent owner fencing")
    @MainActor
    func perRowRetiredGenerationsAreCappedWhilePreservingActiveOwnerFencing() {
        let buffer = FeedScrollMeasurementBuffer<String>(layoutRevision: 7)
        let rowID = "post-hot"
        let activeOwner = UUID()
        let activeFrame = CGRect(x: 0, y: 200, width: 320, height: 64)

        #expect(
            buffer.acceptRowFrame(
                AnyHashable(rowID),
                owner: activeOwner,
                measurement: feedRowMeasurement(frame: activeFrame, layoutRevision: 7, appearanceGeneration: 1)
            )
        )
        #expect(
            buffer.removeRowFrame(
                AnyHashable(rowID),
                owner: activeOwner,
                layoutRevision: 7,
                measurementEpoch: 0,
                appearanceGeneration: 1
            )
        )
        #expect(
            buffer.acceptRowFrame(
                AnyHashable(rowID),
                owner: activeOwner,
                measurement: feedRowMeasurement(frame: activeFrame, layoutRevision: 7, appearanceGeneration: 2)
            )
        )

        var churnedOwners: [UUID] = []
        for index in 0..<20 {
            let owner = UUID()
            churnedOwners.append(owner)
            let frame = CGRect(x: 0, y: CGFloat(240 + index), width: 320, height: 64)
            #expect(
                buffer.acceptRowFrame(
                    AnyHashable(rowID),
                    owner: owner,
                    measurement: feedRowMeasurement(frame: frame, layoutRevision: 7, appearanceGeneration: 1)
                )
            )
            #expect(
                buffer.removeRowFrame(
                    AnyHashable(rowID),
                    owner: owner,
                    layoutRevision: 7,
                    measurementEpoch: 0,
                    appearanceGeneration: 1
                )
            )
        }

        let maxRetiredPerRow = FeedScrollMeasurementBuffer<String>.maxRetiredOwnersPerRow
        #expect(buffer.retiredOwnerCount(for: rowID) == 1 + maxRetiredPerRow)
        #expect(buffer.rowFrames[rowID] == activeFrame)

        #expect(
            !buffer.acceptRowFrame(
                AnyHashable(rowID),
                owner: activeOwner,
                measurement: feedRowMeasurement(
                    frame: CGRect(x: 0, y: 100, width: 320, height: 64),
                    layoutRevision: 7,
                    appearanceGeneration: 1
                )
            )
        )
        #expect(
            !buffer.removeRowFrame(
                AnyHashable(rowID),
                owner: activeOwner,
                layoutRevision: 7,
                measurementEpoch: 0,
                appearanceGeneration: 1
            )
        )

        for recentOwner in churnedOwners.suffix(maxRetiredPerRow) {
            #expect(
                !buffer.acceptRowFrame(
                    AnyHashable(rowID),
                    owner: recentOwner,
                    measurement: feedRowMeasurement(
                        frame: CGRect(x: 0, y: 140, width: 320, height: 64),
                        layoutRevision: 7,
                        appearanceGeneration: 1
                    )
                )
            )
        }

        #expect(
            buffer.removeRowFrame(
                AnyHashable(rowID),
                owner: activeOwner,
                layoutRevision: 7,
                measurementEpoch: 0,
                appearanceGeneration: 2
            )
        )
        #expect(buffer.retiredOwnerCount(for: rowID) == maxRetiredPerRow)
        #expect(
            !buffer.acceptRowFrame(
                AnyHashable(rowID),
                owner: activeOwner,
                measurement: feedRowMeasurement(
                    frame: activeFrame,
                    layoutRevision: 7,
                    appearanceGeneration: 2
                )
            )
        )
    }
}

private struct FreshEpochMeasurementFixture {
    let buffer: FeedScrollMeasurementBuffer<String>
    let owner: UUID
    let frame: CGRect
}

private struct SameOwnerAppearanceFixture {
    let buffer: FeedScrollMeasurementBuffer<String>
    let owner: UUID
    let oldFrame: CGRect
    let newFrame: CGRect
    let oldGeometry: FeedAnchorRowGeometry
    let newGeometry: FeedAnchorRowGeometry
}

@MainActor
private func sameOwnerAppearanceFixture() -> SameOwnerAppearanceFixture {
    let buffer = FeedScrollMeasurementBuffer<String>(layoutRevision: 7)
    let owner = UUID()
    let oldFrame = CGRect(x: 0, y: 180, width: 320, height: 64)
    let newFrame = CGRect(x: 0, y: 203, width: 320, height: 64)
    let oldGeometry = feedRowMeasurement(frame: newFrame, layoutRevision: 7, appearanceGeneration: 1)
    let newGeometry = feedRowMeasurement(frame: newFrame, layoutRevision: 7, appearanceGeneration: 2)
    #expect(
        buffer.acceptRowFrame(
            AnyHashable("post-2"),
            owner: owner,
            measurement: feedRowMeasurement(
                frame: oldFrame,
                layoutRevision: 7,
                appearanceGeneration: 1
            )
        )
    )
    #expect(
        buffer.removeRowFrame(
            AnyHashable("post-2"),
            owner: owner,
            layoutRevision: 7,
            measurementEpoch: 0,
            appearanceGeneration: 1
        )
    )
    #expect(
        buffer.acceptRowFrame(
            AnyHashable("post-2"),
            owner: owner,
            measurement: feedRowMeasurement(
                frame: newFrame,
                layoutRevision: 7,
                appearanceGeneration: 2
            )
        )
    )
    return SameOwnerAppearanceFixture(
        buffer: buffer,
        owner: owner,
        oldFrame: oldFrame,
        newFrame: newFrame,
        oldGeometry: oldGeometry,
        newGeometry: newGeometry
    )
}

@MainActor
private func freshEpochMeasurementFixture() -> FreshEpochMeasurementFixture {
    let buffer = FeedScrollMeasurementBuffer<String>(layoutRevision: 7)
    let owner = UUID()
    let frame = CGRect(x: 0, y: 377, width: 320, height: 113)
    buffer.clearForDisappearance(layoutRevision: 7)
    buffer.activateIngress(measurementEpoch: 1)
    #expect(
        buffer.acceptRowFrame(
            AnyHashable("post-2"),
            owner: owner,
            measurement: feedRowMeasurement(
                frame: frame,
                layoutRevision: 7,
                measurementEpoch: 1,
                appearanceGeneration: 1
            )
        )
    )
    #expect(
        buffer.acceptViewportFrame(
            CGRect(x: 0, y: 400, width: 320, height: 180),
            measurementEpoch: 1
        )
    )
    #expect(
        buffer.acceptScrollMetrics(
            FeedScrollMetrics(
                contentOffsetY: 95,
                topInset: 24,
                contentHeight: 1000,
                viewportHeight: 180
            ),
            measurementEpoch: 1
        )
    )
    return FreshEpochMeasurementFixture(buffer: buffer, owner: owner, frame: frame)
}
