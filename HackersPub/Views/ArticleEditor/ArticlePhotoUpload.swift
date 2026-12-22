import Foundation
import UIKit

struct ArticlePhotoAttachment: Identifiable, Equatable {
    let id = UUID()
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
final class ArticlePhotoUploadCoordinator {
    private var isRunning = false

    func requestAttachmentMutation() -> Bool {
        !isRunning
    }

    func run<Value>(
        operation: @escaping @MainActor () async -> Value
    ) async -> ArticlePhotoUploadRunResult<Value> {
        guard !isRunning else { return .blocked }
        isRunning = true
        defer { isRunning = false }
        return .completed(await operation())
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
