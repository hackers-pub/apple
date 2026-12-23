import Foundation
@testable import HackersPub
import Testing
import UIKit

private func articleSnapshot(
    title: String = "Loaded title",
    content: String = "Loaded content",
    tags: [String] = ["swift"],
    slug: String = "loaded-title",
    language: String = "en",
    allowLlmTranslation: Bool = true,
    pendingPhotos: [ArticlePendingPhotoSnapshot] = [],
    publishedMediumIDs: [String] = []
) -> ArticleEditorSnapshot {
    ArticleEditorSnapshot(
        title: title,
        content: content,
        tags: tags,
        slug: slug,
        language: language,
        allowLlmTranslation: allowLlmTranslation,
        pendingPhotos: pendingPhotos,
        publishedMediumIDs: publishedMediumIDs
    )
}

struct ArticleEditorChangeTrackerTests {
    @Test func baselineTracksNewDraftAndSeedEditsAcrossAllPersistedIntent() {
        let baseline = articleSnapshot()
        var tracker = ArticleEditorChangeTracker()

        tracker.recordBaseline(baseline)

        #expect(!tracker.hasChanges(comparedTo: baseline))
        #expect(tracker.hasChanges(comparedTo: articleSnapshot(title: "Changed title")))
        #expect(tracker.hasChanges(comparedTo: articleSnapshot(content: "Changed content")))
        #expect(tracker.hasChanges(comparedTo: articleSnapshot(tags: ["swift", "ios"])))
        #expect(tracker.hasChanges(comparedTo: articleSnapshot(slug: "custom-slug")))
        #expect(tracker.hasChanges(comparedTo: articleSnapshot(language: "ko")))
        #expect(tracker.hasChanges(comparedTo: articleSnapshot(allowLlmTranslation: false)))
        #expect(tracker.hasChanges(comparedTo: articleSnapshot(
            pendingPhotos: [ArticlePendingPhotoSnapshot(id: UUID(), alt: "Diagram")]
        )))
        #expect(tracker.hasChanges(comparedTo: articleSnapshot(publishedMediumIDs: ["medium-id"])))
    }
}

@MainActor
struct ArticleEditorMutationCoordinatorTests {
    @Test func delayedSaveCannotCommitOrDismissAfterTheRevisionChanges() async {
        let coordinator = ArticleEditorMutationCoordinator()
        let suspension = ControlledArticleOperation<ArticleMutationResponse<ArticleSavedDraft>>()
        var current = articleSnapshot()
        var mutationCalls = 0
        var commits = 0

        let task = Task {
            await coordinator.save(
                snapshot: current,
                currentSnapshot: { current },
                operation: {
                    mutationCalls += 1
                    return await suspension.run()
                }
            )
        }
        await suspension.waitUntilStarted()
        current = articleSnapshot(content: "Edited while saving")
        suspension.resume(returning: .success(ArticleSavedDraft(id: "draft-id", uuid: "draft-uuid", revision: 1)))

        let result = await task.value
        if case .current = result {
            commits += 1
        }

        #expect(mutationCalls == 1)
        #expect(commits == 0)
        guard case .stale = result else {
            Issue.record("Expected a stale save result")
            return
        }
    }

    @Test func twoRapidSavesInvokeTheMutationOnlyOnce() async {
        let coordinator = ArticleEditorMutationCoordinator()
        let suspension = ControlledArticleOperation<ArticleMutationResponse<ArticleSavedDraft>>()
        let snapshot = articleSnapshot()
        var mutationCalls = 0

        let first = Task {
            await coordinator.save(
                snapshot: snapshot,
                currentSnapshot: { snapshot },
                operation: {
                    mutationCalls += 1
                    return await suspension.run()
                }
            )
        }
        await suspension.waitUntilStarted()

        let second = await coordinator.save(
            snapshot: snapshot,
            currentSnapshot: { snapshot },
            operation: {
                mutationCalls += 1
                return .success(ArticleSavedDraft(id: "duplicate", uuid: "duplicate", revision: 1))
            }
        )

        suspension.resume(returning: .success(ArticleSavedDraft(id: "draft-id", uuid: "draft-uuid", revision: 1)))
        _ = await first.value

        #expect(mutationCalls == 1)
        guard case .blocked = second else {
            Issue.record("Expected the second save to be blocked")
            return
        }
    }

    @Test func revisionChangeDuringDraftSavePreventsThePublishMutation() async {
        let coordinator = ArticleEditorMutationCoordinator()
        let suspension = ControlledArticleOperation<ArticleMutationResponse<ArticleSavedDraft>>()
        var current = articleSnapshot()
        var publishCalls = 0

        let task = Task {
            await coordinator.publish(
                snapshot: current,
                currentSnapshot: { current },
                saveDraft: {
                    await suspension.run()
                },
                publishDraft: { _ in
                    publishCalls += 1
                    return .success(())
                }
            )
        }
        await suspension.waitUntilStarted()
        current = articleSnapshot(slug: "changed-after-submit")
        suspension.resume(returning: .success(ArticleSavedDraft(id: "draft-id", uuid: "draft-uuid", revision: 1)))

        let result = await task.value

        #expect(publishCalls == 0)
        guard case .stale = result else {
            Issue.record("Expected the publish workflow to become stale")
            return
        }
    }
}

@MainActor
private final class ControlledArticleOperation<Value: Sendable> {
    private var resultContinuation: CheckedContinuation<Value, Never>?
    private var startContinuations: [CheckedContinuation<Void, Never>] = []
    private var started = false

    func run() async -> Value {
        started = true
        let waiters = startContinuations
        startContinuations.removeAll()
        waiters.forEach { $0.resume() }
        return await withCheckedContinuation { continuation in
            resultContinuation = continuation
        }
    }

    func waitUntilStarted() async {
        guard !started else { return }
        await withCheckedContinuation { continuation in
            startContinuations.append(continuation)
        }
    }

    func resume(returning value: Value) {
        resultContinuation?.resume(returning: value)
        resultContinuation = nil
    }
}

struct ArticlePhotoUploadQueueTests {
    @Test func completedPhotosLeaveThePendingQueueBeforeALaterUploadFails() {
        let first = UUID()
        let second = UUID()
        let failing = UUID()
        var queue = ArticlePhotoUploadQueue(attachmentIDs: [first, second, failing])

        queue.markSucceeded(first)
        queue.markSucceeded(second)

        #expect(!queue.isPending(first))
        #expect(!queue.isPending(second))
        #expect(queue.isPending(failing))
    }
}

@MainActor
struct ArticlePhotoUploadCoordinatorTests {
    @Test func attachmentMutationIsRejectedWhileAnUploadIsSuspended() async {
        let coordinator = ArticlePhotoUploadCoordinator()
        let suspension = ControlledArticleOperation<Void>()
        let first = UUID()
        let second = UUID()
        var attachmentIDs = [first, second]
        var uploadRuns = 0

        let task = Task {
            await coordinator.run {
                uploadRuns += 1
                return await suspension.run()
            }
        }
        await suspension.waitUntilStarted()

        if coordinator.requestAttachmentMutation() {
            attachmentIDs.removeAll { $0 == second }
        }

        #expect(attachmentIDs == [first, second])
        #expect(uploadRuns == 1)
        suspension.resume(returning: ())
        _ = await task.value
        #expect(coordinator.requestAttachmentMutation())
    }

    @Test func cancellingStopsTheTransferAndTheNextPhoto() async {
        let coordinator = ArticlePhotoUploadCoordinator()
        let started = AsyncStream.makeStream(of: Void.self)
        var attached: [Int] = []
        var stopped = false

        let run = Task {
            await coordinator.run {
                do {
                    for number in 1 ... 3 {
                        try coordinator.startPhoto(number, of: 3)
                        try await coordinator.transfer {
                            guard number == 2 else { return }
                            started.continuation.yield()
                            try await Task.sleep(for: .seconds(60))
                        }
                        attached.append(number)
                    }
                } catch {
                    stopped = error is CancellationError
                }
            }
        }
        for await _ in started.stream { break }
        #expect(coordinator.progress == .uploading(photo: 2, count: 3))

        coordinator.cancel()
        #expect(coordinator.isCancelling)
        _ = await run.value

        #expect(attached == [1])
        #expect(stopped)
        #expect(coordinator.progress == nil)
        #expect(!coordinator.isCancelling)
        #expect(coordinator.requestAttachmentMutation())
    }

    @Test func cancellingWhileAPhotoIsAttachedStopsBeforeTheNextOne() async {
        let coordinator = ArticlePhotoUploadCoordinator()
        var attached: [Int] = []

        _ = await coordinator.run {
            do {
                for number in 1 ... 2 {
                    try coordinator.startPhoto(number, of: 2)
                    try await coordinator.transfer {}
                    coordinator.cancel()
                    attached.append(number)
                }
            } catch {}
        }

        #expect(attached == [1])
    }

    @Test func attachInvalidInputNeverReturnsTheRawServerPath() {
        let rawPath = "input.media[0].privateInternalField"
        let message = ArticlePhotoAttachErrorMessage.localizedMessage(for: rawPath)

        #expect(message == ArticleInvalidInputMessage.localizedMessage(for: rawPath))
        #expect(!message.contains(rawPath))
        #expect(!message.contains("privateInternalField"))
    }
}

struct ArticleEditorOperationGateTests {
    @Test func busyOrFailedSaveCannotMakeAStaleDraftPublishable() {
        let idle = ArticleEditorOperationGate(hasValidTitle: true, isBusy: false)
        let busy = ArticleEditorOperationGate(hasValidTitle: true, isBusy: true)

        #expect(idle.canStartSaveDraft)
        #expect(idle.canStartPublish)
        #expect(!busy.canStartSaveDraft)
        #expect(!busy.canStartPublish)
    }

    @Test func photoUploadAllowsMediaDraftCreationWhileBlockingManualDraftSaveAndPublish() {
        let uploading = ArticleEditorOperationGate(
            hasValidTitle: true,
            isUploadingPhotoAttachments: true
        )
        #expect(!uploading.canStartSaveDraft)
        #expect(!uploading.canStartPublish)
        #expect(uploading.canStartSaveDraftForMedia)

        let savingDuringUpload = ArticleEditorOperationGate(
            hasValidTitle: true,
            isSaving: true,
            isUploadingPhotoAttachments: true
        )
        #expect(!savingDuringUpload.canStartSaveDraftForMedia)

        let loadingDuringUpload = ArticleEditorOperationGate(
            hasValidTitle: true,
            isLoading: true,
            isUploadingPhotoAttachments: true
        )
        #expect(!loadingDuringUpload.canStartSaveDraftForMedia)

        let publishingDuringUpload = ArticleEditorOperationGate(
            hasValidTitle: true,
            isPublishing: true,
            isUploadingPhotoAttachments: true
        )
        #expect(!publishingDuringUpload.canStartSaveDraftForMedia)

        let loadingPhotosDuringUpload = ArticleEditorOperationGate(
            hasValidTitle: true,
            isLoadingPhotoAttachments: true,
            isUploadingPhotoAttachments: true
        )
        #expect(!loadingPhotosDuringUpload.canStartSaveDraftForMedia)
    }

    @Test func aDraftWithoutATitleCanBeSavedButNotPublished() {
        let untitled = ArticleEditorOperationGate(hasValidTitle: false)
        #expect(untitled.canStartSaveDraft)
        #expect(untitled.canStartSaveDraftForMedia)
        #expect(!untitled.canStartPublish)

        let empty = ArticleEditorOperationGate(hasValidTitle: false, hasContent: false)
        #expect(!empty.canStartSaveDraft)
        #expect(empty.canStartSaveDraftForMedia)
    }
}

@MainActor
struct ArticlePhotoAttachmentCacheTests {
    @Test func uploadedMediumIDDefaultsToNilAndIsRetainedOnAttachment() {
        var attachment = ArticlePhotoAttachment(data: Data([0x01]), image: UIImage())

        #expect(attachment.uploadedMediumID == nil)

        attachment.uploadedMediumID = "medium-1"

        #expect(attachment.uploadedMediumID == "medium-1")
    }

    @Test func cachedMediumIDIsPersistedByAttachmentIDAfterIndexShiftAndReusedOnRetry() async throws {
        let first = ArticlePhotoAttachment(data: Data([0x01]), image: UIImage())
        let second = ArticlePhotoAttachment(data: Data([0x02]), image: UIImage())
        var attachments = [first, second]
        var uploadCalls: [UUID: Int] = [:]

        let firstMediumID = try await ArticlePhotoAttachmentUploadCache.resolveMediumID(
            for: first,
            currentAttachments: { attachments },
            cacheMediumID: { id, mediumID in
                if let index = attachments.firstIndex(where: { $0.id == id }) {
                    attachments[index].uploadedMediumID = mediumID
                }
            },
            upload: { _ in
                uploadCalls[first.id, default: 0] += 1
                return "medium-first"
            }
        )
        #expect(firstMediumID == "medium-first")
        attachments.removeAll { $0.id == first.id }

        // `second` shifted from index 1 to index 0; lookup by ID still caches its medium ID.
        let secondMediumID = try await ArticlePhotoAttachmentUploadCache.resolveMediumID(
            for: second,
            currentAttachments: { attachments },
            cacheMediumID: { id, mediumID in
                if let index = attachments.firstIndex(where: { $0.id == id }) {
                    attachments[index].uploadedMediumID = mediumID
                }
            },
            upload: { _ in
                uploadCalls[second.id, default: 0] += 1
                return "medium-second"
            }
        )
        #expect(secondMediumID == "medium-second")
        #expect(attachments.count == 1)
        #expect(attachments[0].uploadedMediumID == "medium-second")

        // Retrying `second` after attach failure reuses the cached medium ID without re-uploading.
        let retriedSecondMediumID = try await ArticlePhotoAttachmentUploadCache.resolveMediumID(
            for: second,
            currentAttachments: { attachments },
            cacheMediumID: { id, mediumID in
                if let index = attachments.firstIndex(where: { $0.id == id }) {
                    attachments[index].uploadedMediumID = mediumID
                }
            },
            upload: { _ in
                uploadCalls[second.id, default: 0] += 1
                return "unexpected-reupload"
            }
        )
        #expect(retriedSecondMediumID == "medium-second")
        #expect(uploadCalls[first.id] == 1)
        #expect(uploadCalls[second.id] == 1)
    }
}

@MainActor
struct ArticlePhotoCapacityPolicyTests {
    @Test func cumulativePhotoCapLimitsRemainingCapacityAndPickerSelection() {
        #expect(ArticleEditorView.maximumPhotoAttachmentCount == 10)
        #expect(ArticlePhotoCapacityPolicy.remainingCapacity(currentCount: 0) == 10)
        #expect(ArticlePhotoCapacityPolicy.remainingCapacity(currentCount: 7) == 3)
        #expect(ArticlePhotoCapacityPolicy.remainingCapacity(currentCount: 10) == 0)
        #expect(ArticlePhotoCapacityPolicy.remainingCapacity(currentCount: 12) == 0)

        let pickedItems = [1, 2, 3, 4, 5]
        let partialCapacity = ArticlePhotoCapacityPolicy.remainingCapacity(currentCount: 7)
        #expect(max(1, partialCapacity) == 3)
        #expect(Array(pickedItems.prefix(partialCapacity)) == [1, 2, 3])

        let fullCapacity = ArticlePhotoCapacityPolicy.remainingCapacity(currentCount: 10)
        #expect(max(1, fullCapacity) == 1)
        #expect(Array(pickedItems.prefix(fullCapacity)).isEmpty)
    }
}

struct ArticleInvalidInputMessageTests {
    @Test func mapsKnownFieldsAndKeepsUnknownServerPathsOutOfUserCopy() {
        #expect(ArticleInvalidInputMessage.localizationKey(for: "input.title") == "article.error.invalidTitle")
        #expect(ArticleInvalidInputMessage.localizationKey(for: "tags[0]") == "article.error.invalidTags")
        #expect(
            ArticleInvalidInputMessage.localizationKey(for: "private.internalField")
                == "article.error.invalidInput"
        )
    }
}
