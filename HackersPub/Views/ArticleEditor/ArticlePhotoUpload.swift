import Foundation
import UIKit

struct ArticlePhotoAttachment: Identifiable, Equatable {
    var id = UUID()
    let data: Data
    let image: UIImage
    var alt = ""
    var uploadedMediumID: String?
}

struct ArticlePhotoUploadQueue {
    private var pendingAttachmentIDs: Set<UUID>

    init(attachmentIDs: [UUID]) {
        pendingAttachmentIDs = Set(attachmentIDs)
    }

    mutating func markSucceeded(_ attachmentID: UUID) {
        pendingAttachmentIDs.remove(attachmentID)
    }

    func isPending(_ attachmentID: UUID) -> Bool {
        pendingAttachmentIDs.contains(attachmentID)
    }
}

enum ArticlePhotoUploadRunResult<Value: Sendable>: Sendable {
    case blocked
    case completed(Value)
}

@MainActor
@Observable
final class ArticlePhotoUploadCoordinator {
    private(set) var progress: ComposeSubmissionProgress?
    /// Set until the run has stopped. A photo that is already being attached is still finished,
    /// because nobody could tell whether the server had attached it.
    private(set) var isCancelling = false
    @ObservationIgnored private var isRunning = false
    @ObservationIgnored private var cancelTransfer: (() -> Void)?

    func requestAttachmentMutation() -> Bool {
        !isRunning
    }

    func run<Value>(
        operation: @escaping @MainActor () async -> Value
    ) async -> ArticlePhotoUploadRunResult<Value> {
        guard !isRunning else { return .blocked }
        isRunning = true
        defer {
            isRunning = false
            isCancelling = false
            progress = nil
        }
        return .completed(await operation())
    }

    func cancel() {
        guard isRunning else { return }
        isCancelling = true
        cancelTransfer?()
    }

    /// Throws `CancellationError` when the author stopped the run.
    func startPhoto(_ number: Int, of count: Int) throws {
        guard !isCancelling else { throw CancellationError() }
        progress = .uploading(photo: number, count: count)
    }

    /// Runs the part of an upload that can be stopped without a trace in the article.
    func transfer<Value: Sendable>(
        _ operation: @escaping @MainActor () async throws -> Value
    ) async throws -> Value {
        let transfer = Task { try await operation() }
        cancelTransfer = transfer.cancel
        defer { cancelTransfer = nil }
        do {
            return try await transfer.value
        } catch where isCancelling {
            throw CancellationError()
        }
    }
}

enum ArticlePhotoCapacityPolicy {
    static let maximumAttachmentCount = 10

    static func remainingCapacity(
        currentCount: Int,
        maximumCount: Int = maximumAttachmentCount
    ) -> Int {
        max(0, maximumCount - currentCount)
    }
}

@MainActor
enum ArticlePhotoAttachmentUploadCache {
    static func resolveMediumID(
        for attachment: ArticlePhotoAttachment,
        currentAttachments: @MainActor () -> [ArticlePhotoAttachment],
        cacheMediumID: @MainActor (ArticlePhotoAttachment.ID, String) -> Void,
        upload: @MainActor (Data) async throws -> String
    ) async throws -> String {
        let current = currentAttachments().first(where: { $0.id == attachment.id }) ?? attachment
        if let cachedMediumID = current.uploadedMediumID {
            return cachedMediumID
        }
        let uploadedMediumID = try await upload(current.data)
        cacheMediumID(attachment.id, uploadedMediumID)
        return uploadedMediumID
    }
}
