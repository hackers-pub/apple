import Foundation
@testable import HackersPub
import SwiftUI
import Testing
import UIKit

@MainActor
struct ComposePhotoUploadTests {
    @Test func completedUploadIsRememberedForRetry() {
        var attachment = PendingPhotoAttachment(data: Data(), image: UIImage())

        #expect(attachment.requiresUpload)

        attachment.recordUploadedMedium(id: "medium-1")

        #expect(!attachment.requiresUpload)
        #expect(attachment.uploadedMediumID == "medium-1")
    }

    @Test func deletedAttachmentDoesNotKeepReusableMediumIdentity() {
        var attachment = PendingPhotoAttachment(data: Data(), image: UIImage())
        attachment.recordUploadedMedium(id: "medium-1")
        let deletedID = attachment.id
        var attachments = [attachment]

        attachments.removeAll { $0.id == deletedID }

        #expect(!attachments.contains { $0.uploadedMediumID == "medium-1" })
    }

    @Test func completedAttachmentUploadIsReusedAfterALaterAttachmentFails() async throws {
        let first = PendingPhotoAttachment(data: Data([1]), image: UIImage())
        let second = PendingPhotoAttachment(data: Data([2]), image: UIImage())
        let store = TestPhotoAttachmentStore(attachments: [first, second])
        let adapter = ComposePhotoAttachmentUploadAdapter(attachments: store.binding)

        do {
            _ = try await adapter.upload { attachment in
                let attempt = store.recordUpload(for: attachment.id)
                if attachment.id == second.id, attempt == 1 {
                    throw TestPhotoAttachmentUploadError.expectedFailure
                }
                return attachment.id == first.id ? "medium-first" : "medium-second"
            }
            Issue.record("The first upload should fail after caching the first attachment")
        } catch TestPhotoAttachmentUploadError.expectedFailure {
            // Expected: the first completed upload is retained for retry.
        }

        #expect(store.attachment(id: first.id)?.uploadedMediumID == "medium-first")
        #expect(store.attachment(id: second.id)?.uploadedMediumID == nil)

        let media = try await adapter.upload { attachment in
            let attempt = store.recordUpload(for: attachment.id)
            #expect(attempt == 2)
            return "medium-second"
        }

        #expect(media.count == 2)
        #expect(store.uploadCalls[first.id] == 1)
        #expect(store.uploadCalls[second.id] == 2)
        #expect(store.attachment(id: second.id)?.uploadedMediumID == "medium-second")
    }

    @Test func decodedThumbnailDownsamplesLargeImageToMaxPixelSize() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 900), format: format)
        let sourceImage = renderer.image { context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: 900))
        }
        let imageData = try #require(sourceImage.pngData())

        let thumbnail = try #require(
            ImagePayloadPolicy.decodedThumbnail(from: imageData, maxPixelSize: 640)
        )
        let cgImage = try #require(thumbnail.cgImage)

        #expect(max(cgImage.width, cgImage.height) <= 640)
        #expect(cgImage.width == 640)
        #expect(cgImage.height == 480)
    }

    @Test func decodedThumbnailRejectsEmptyAndInvalidBytes() {
        #expect(ImagePayloadPolicy.decodedThumbnail(from: Data()) == nil)
        #expect(ImagePayloadPolicy.decodedThumbnail(from: Data("not-an-image".utf8)) == nil)
    }

    @Test func inPlaceUploadMetadataRecordingPreservesConcurrentAltEdits() async throws {
        let attachment = PendingPhotoAttachment(data: Data([1, 2, 3]), image: UIImage())
        let store = TestPhotoAttachmentStore(attachments: [attachment])
        let adapter = ComposePhotoAttachmentUploadAdapter(attachments: store.binding)

        _ = try await adapter.upload { _ in
            store.attachments[0].alt = "Edited while uploading"
            return "medium-uploaded"
        }

        let updated = try #require(store.attachment(id: attachment.id))
        #expect(updated.uploadedMediumID == "medium-uploaded")
        #expect(updated.alt == "Edited while uploading")

        var direct = PendingPhotoAttachment(data: Data([4, 5, 6]), image: UIImage(), alt: "Manual description")
        direct.recordUploadedMedium(id: "medium-2", nodeID: "node-2")
        #expect(direct.uploadedMediumID == "medium-2")
        #expect(direct.uploadedMediumNodeID == "node-2")
        #expect(direct.alt == "Manual description")
    }

    @Test func altTextEditedWhileGenerationIsSuspendedSurvivesCompletion() async throws {
        let attachment = PendingPhotoAttachment(data: Data([7, 8, 9]), image: UIImage())
        let store = TestPhotoAttachmentStore(attachments: [attachment])
        let generator = ComposePhotoAltTextGenerator(attachments: store.binding)
        let gate = SuspendedAltTextGeneration()

        let generation = Task {
            try await generator.generate(
                for: attachment.id,
                upload: { _ in .init(id: "medium-1", nodeID: "node-1") },
                generateAltText: { nodeID in try await gate.generate(nodeID: nodeID) }
            )
        }
        guard await gate.expectSuspension(of: generation) else { return }
        #expect(gate.requestedNodeID == "node-1")
        #expect(store.attachment(id: attachment.id)?.uploadedMediumNodeID == "node-1")

        store.attachments[0].alt = "Edited during generation"
        gate.release(with: "Generated description")
        let result = try await generation.value

        #expect(result == "Edited during generation")
        #expect(store.attachment(id: attachment.id)?.alt == "Edited during generation")
        #expect(store.attachment(id: attachment.id)?.uploadedMediumID == "medium-1")
    }

    @Test func altTextGenerationAppliesWhenUntouched() async throws {
        var attachment = PendingPhotoAttachment(data: Data([1]), image: UIImage())
        attachment.recordUploadedMedium(id: "medium-1", nodeID: "node-1")
        let store = TestPhotoAttachmentStore(attachments: [attachment])
        let generator = ComposePhotoAltTextGenerator(attachments: store.binding)
        let gate = SuspendedAltTextGeneration()

        let generation = Task {
            try await generator.generate(
                for: attachment.id,
                upload: { _ in
                    Issue.record("An uploaded attachment must not be uploaded again")
                    return .init(id: "unexpected", nodeID: "unexpected")
                },
                generateAltText: { nodeID in try await gate.generate(nodeID: nodeID) }
            )
        }
        guard await gate.expectSuspension(of: generation) else { return }
        gate.release(with: "Generated description")
        let result = try await generation.value

        #expect(gate.requestedNodeID == "node-1")
        #expect(result == "Generated description")
        #expect(store.attachment(id: attachment.id)?.alt == "Generated description")
    }

    /// R5: a generation that exits before reaching the gate ends the wait with a
    /// named outcome instead of leaving the test suspended forever.
    @Test func suspensionWaitEndsWhenGenerationExitsEarly() async throws {
        let attachment = PendingPhotoAttachment(data: Data([3]), image: UIImage())
        let store = TestPhotoAttachmentStore(attachments: [attachment])
        let generator = ComposePhotoAltTextGenerator(attachments: store.binding)
        let gate = SuspendedAltTextGeneration()

        let generation = Task {
            try await generator.generate(
                for: attachment.id,
                upload: { _ in throw TestPhotoAttachmentUploadError.expectedFailure },
                generateAltText: { nodeID in try await gate.generate(nodeID: nodeID) }
            )
        }

        let outcome = await gate.waitForSuspension(of: generation, timeout: .seconds(30))
        #expect(outcome == .generationFinished)
        #expect(gate.requestedNodeID == nil)
        await #expect(throws: TestPhotoAttachmentUploadError.self) { try await generation.value }
    }

    /// R5: a generation that never reaches the gate and never finishes ends the
    /// wait at the deadline.
    @Test func suspensionWaitEndsAtTheDeadline() async {
        let gate = SuspendedAltTextGeneration()
        let stalled = Task<String?, Error> {
            try await Task.sleep(for: .seconds(60))
            return nil
        }

        let outcome = await gate.waitForSuspension(of: stalled, timeout: .milliseconds(50))
        #expect(outcome == .timedOut)
        stalled.cancel()
        _ = try? await stalled.value
    }
}

@MainActor
private final class TestPhotoAttachmentStore {
    var attachments: [PendingPhotoAttachment]
    private(set) var uploadCalls: [UUID: Int] = [:]

    init(attachments: [PendingPhotoAttachment]) {
        self.attachments = attachments
    }

    var binding: Binding<[PendingPhotoAttachment]> {
        Binding(
            get: { self.attachments },
            set: { self.attachments = $0 }
        )
    }

    func attachment(id: UUID) -> PendingPhotoAttachment? {
        attachments.first { $0.id == id }
    }

    func recordUpload(for id: UUID) -> Int {
        uploadCalls[id, default: 0] += 1
        return uploadCalls[id, default: 0]
    }
}

private enum TestPhotoAttachmentUploadError: Error {
    case expectedFailure
}

/// An alt-text generator that suspends until the test releases it.
@MainActor
private final class SuspendedAltTextGeneration {
    enum SuspensionOutcome: Equatable {
        case suspended
        case generationFinished
        case timedOut
    }

    private(set) var requestedNodeID: String?
    private var continuation: CheckedContinuation<String, Error>?
    private var suspensionWaiters: [UUID: CheckedContinuation<SuspensionOutcome, Never>] = [:]

    func generate(nodeID: String) async throws -> String {
        requestedNodeID = nodeID
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            resumeAllWaiters(with: .suspended)
        }
    }

    /// Waits until generation suspends at the gate, `generation` finishes, or
    /// `timeout` elapses, whichever comes first. Every exit resumes the waiter
    /// exactly once and cancels the watcher tasks.
    func waitForSuspension<Success>(
        of generation: Task<Success, Error>,
        timeout: Duration = .seconds(10)
    ) async -> SuspensionOutcome {
        guard continuation == nil else { return .suspended }

        let id = UUID()
        var watchers: [Task<Void, Never>] = []
        let outcome = await withCheckedContinuation { waiter in
            suspensionWaiters[id] = waiter
            watchers.append(Task { @MainActor [weak self] in
                _ = await generation.result
                self?.resumeWaiter(id, with: .generationFinished)
            })
            watchers.append(Task { @MainActor [weak self] in
                guard (try? await Task.sleep(for: timeout)) != nil else { return }
                self?.resumeWaiter(id, with: .timedOut)
            })
        }
        watchers.forEach { $0.cancel() }
        return outcome
    }

    /// Waits for suspension and records a named issue when generation exits or
    /// stalls first, failing the gated generation so no continuation is left.
    func expectSuspension<Success>(
        of generation: Task<Success, Error>,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async -> Bool {
        let outcome = await waitForSuspension(of: generation)
        guard outcome == .suspended else {
            Issue.record(
                "Alt-text generation did not suspend at the gate: \(outcome)",
                sourceLocation: sourceLocation
            )
            fail(with: CancellationError())
            generation.cancel()
            return false
        }
        return true
    }

    func release(with text: String) {
        continuation?.resume(returning: text)
        continuation = nil
    }

    func fail(with error: Error) {
        continuation?.resume(throwing: error)
        continuation = nil
    }

    private func resumeWaiter(_ id: UUID, with outcome: SuspensionOutcome) {
        suspensionWaiters.removeValue(forKey: id)?.resume(returning: outcome)
    }

    private func resumeAllWaiters(with outcome: SuspensionOutcome) {
        let waiters = suspensionWaiters
        suspensionWaiters = [:]
        waiters.values.forEach { $0.resume(returning: outcome) }
    }
}
