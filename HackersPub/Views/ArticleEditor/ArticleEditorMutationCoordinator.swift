import Foundation

struct ArticleSavedDraft: Equatable, Sendable {
    let id: String
    let uuid: String
    let revision: Int
}

enum ArticleMutationResponse<Value: Sendable>: Sendable {
    case success(Value)
    case failure(String)
    /// The server has a version this editor has not seen. Nothing was changed.
    case conflict
}

enum ArticlePublishWorkflowResponse: Sendable {
    case published(ArticleSavedDraft)
    case failed(String)
    case conflict
    case staleAfterSave(ArticleSavedDraft)
}

@MainActor
final class ArticleEditorMutationCoordinator {
    private let gate = RevisionedSingleFlightCoordinator<ArticleEditorSnapshot>()

    func save(
        snapshot: ArticleEditorSnapshot,
        currentSnapshot: @escaping @MainActor () -> ArticleEditorSnapshot,
        operation: @escaping @MainActor () async -> ArticleMutationResponse<ArticleSavedDraft>
    ) async -> RevisionedOperationResult<ArticleMutationResponse<ArticleSavedDraft>> {
        await gate.run(revision: snapshot, currentRevision: currentSnapshot) { _ in
            await operation()
        }
    }

    func publish(
        snapshot: ArticleEditorSnapshot,
        currentSnapshot: @escaping @MainActor () -> ArticleEditorSnapshot,
        saveDraft: @escaping @MainActor () async -> ArticleMutationResponse<ArticleSavedDraft>,
        publishDraft: @escaping @MainActor (ArticleSavedDraft) async -> ArticleMutationResponse<Void>
    ) async -> RevisionedOperationResult<ArticlePublishWorkflowResponse> {
        await gate.run(revision: snapshot, currentRevision: currentSnapshot) { isCurrent in
            switch await saveDraft() {
            case let .failure(message):
                return .failed(message)
            case .conflict:
                return .conflict
            case let .success(savedDraft):
                guard isCurrent() else {
                    return .staleAfterSave(savedDraft)
                }
                switch await publishDraft(savedDraft) {
                case .success:
                    return .published(savedDraft)
                case let .failure(message):
                    return .failed(message)
                case .conflict:
                    return .conflict
                }
            }
        }
    }

    func update(
        snapshot: ArticleEditorSnapshot,
        currentSnapshot: @escaping @MainActor () -> ArticleEditorSnapshot,
        operation: @escaping @MainActor () async -> ArticleMutationResponse<Void>
    ) async -> RevisionedOperationResult<ArticleMutationResponse<Void>> {
        await gate.run(revision: snapshot, currentRevision: currentSnapshot) { _ in
            await operation()
        }
    }
}
