import Foundation
@testable import HackersPub
import Testing

@MainActor
struct ArticleDraftRevisionTests {
    private let server = DraftServer()
    private let text = ArticleDraftText(title: "Title", content: "Body", tags: ["swift"])

    @Test func theFirstSaveSendsAClientUUIDAndLaterOnesTheRevision() async throws {
        let workflow = ArticleDraftWorkflow(services: server.services)
        #expect(!workflow.hasSaved)

        _ = await workflow.save(text)
        // The editor reloads the draft list when it closes, however it closes.
        #expect(workflow.hasSaved)
        _ = await workflow.save(text)

        #expect(server.saves.count == 2)
        #expect(server.saves[0].id == nil)
        #expect(server.saves[0].revision == nil)
        #expect(UUID(uuidString: server.saves[0].uuid) != nil)
        #expect(server.saves[1].id == "draft-1")
        #expect(server.saves[1].revision == 1)
        #expect(workflow.identity.revision == 2)

        let first = ArticleDraftServices.saveMutation(text: text, identity: server.saves[0])
        #expect(first.uuid == .some(server.saves[0].uuid))
        #expect(first.id == .none)
        #expect(first.revision == .none)
        let second = ArticleDraftServices.saveMutation(text: text, identity: server.saves[1])
        #expect(second.uuid == .none)
        #expect(second.id == .some("draft-1"))
        #expect(second.revision == .some(1))
    }

    @Test func aRepeatedFirstSaveUsesTheSameUUID() async {
        let workflow = ArticleDraftWorkflow(services: server.services)
        server.losesNextAnswer = true

        guard case .failure = await workflow.save(text) else {
            Issue.record("Expected the lost answer to be reported")
            return
        }
        _ = await workflow.save(text)

        #expect(server.saves.count == 2)
        #expect(server.saves[0].uuid == server.saves[1].uuid)
        #expect(server.drafts.count == 1)
    }

    @Test func aLostFirstSaveNeverReplacesAnEditMadeElsewhere() async throws {
        let workflow = ArticleDraftWorkflow(services: server.services)
        server.losesNextAnswer = true
        _ = await workflow.save(text)
        server.editElsewhere(content: "Web edit")

        // Also not after the question was closed without an answer.
        for _ in 1 ... 2 {
            guard case .conflict = await workflow.save(text) else {
                Issue.record("Expected a conflict")
                return
            }
            #expect(workflow.conflictingRevision == 2)
            workflow.dismissConflict()
        }
        #expect(server.drafts["draft-1"]?.text.content == "Web edit")
        #expect(workflow.storedDraftID == "draft-1")

        workflow.overwriteOnNextSave(revision: 2)
        guard case .success = await workflow.save(text) else {
            Issue.record("Expected the overwrite to succeed")
            return
        }
        #expect(server.drafts["draft-1"]?.text == text)
        #expect(server.drafts.count == 1)
    }

    @Test func aFirstSaveThatNeverArrivedIsSentAgain() async {
        let workflow = ArticleDraftWorkflow(services: server.services)
        server.losesNextRequest = true
        _ = await workflow.save(text)
        #expect(server.drafts.isEmpty)

        guard case .success = await workflow.save(text) else {
            Issue.record("Expected the save to succeed")
            return
        }
        #expect(server.drafts.count == 1)
    }

    @Test func nothingIsWrittenWhileTheFirstSaveCannotBeLookedUp() async {
        let workflow = ArticleDraftWorkflow(services: server.services)
        server.losesNextAnswer = true
        _ = await workflow.save(text)
        server.findError = URLError(.timedOut)

        guard case .failure = await workflow.save(text) else {
            Issue.record("Expected the failure to be reported")
            return
        }
        #expect(server.saves.count == 1)
    }

    @Test func anInterruptedFirstSaveIsLookedUpAfterARestore() async throws {
        let interrupted = ArticleDraftWorkflow(services: server.services)
        var stored: Data?
        _ = await interrupted.save(text) {
            // The app can end right after this.
            stored = try? JSONEncoder().encode(interrupted.identity)
        }
        server.editElsewhere(content: "Web edit")

        let workflow = ArticleDraftWorkflow(services: server.services)
        try workflow.restore(JSONDecoder().decode(ArticleDraftIdentity.self, from: #require(stored)))

        guard case .conflict = await workflow.save(text) else {
            Issue.record("Expected a conflict")
            return
        }
        #expect(server.drafts["draft-1"]?.text.content == "Web edit")
    }

    @Test func anInterruptedPublishIsNotRepeatedAsASecondArticle() async throws {
        let interrupted = try await openedWorkflow()
        guard case let .success(draft) = await interrupted.save(text) else {
            Issue.record("Expected the save to succeed")
            return
        }
        var stored: ArticleDraftIdentity?
        server.losesNextAnswer = true
        _ = await interrupted.publish(draft, snapshot: snapshot) { stored = interrupted.identity }

        for identity in try [#require(stored), interrupted.identity] {
            let workflow = ArticleDraftWorkflow(services: server.services)
            workflow.restore(identity)
            let savesBefore = server.saves.count
            guard case let .failure(message) = await workflow.save(text) else {
                Issue.record("Expected a warning before anything is written")
                return
            }
            #expect(message == NSLocalizedString("article.publishUnconfirmed", comment: ""))
            #expect(server.saves.count == savesBefore)
        }
    }

    @Test func aRefusedPublishLeavesNoMark() async throws {
        let workflow = try await openedWorkflow()
        server.error = ServiceResponseError.notAllowed
        _ = await workflow.publish(
            ArticleSavedDraft(id: "draft-1", uuid: "uuid-1", revision: 1),
            snapshot: snapshot
        )
        #expect(!workflow.identity.isPublishUnconfirmed)
    }

    @Test func publishingSendsTheRevisionThatWasJustSaved() async {
        let workflow = ArticleDraftWorkflow(services: server.services)
        guard case let .success(draft) = await workflow.save(text) else {
            Issue.record("Expected the save to succeed")
            return
        }

        _ = await workflow.publish(draft, snapshot: snapshot)

        #expect(server.publishedRevisions == [1])
        let mutation = ArticleDraftServices.publishMutation(draft: draft, snapshot: snapshot)
        #expect(mutation.revision == .some(1))
    }

    @Test func aNewerVersionStopsTheSaveUntilTheAuthorDecides() async throws {
        let workflow = try await openedWorkflow()
        server.editElsewhere(content: "Web edit")

        guard case .conflict = await workflow.save(text) else {
            Issue.record("Expected a conflict")
            return
        }

        #expect(workflow.conflictingRevision == 2)
        #expect(server.drafts["draft-1"]?.text.content == "Web edit")
    }

    @Test func overwritingReplacesOnlyTheVersionTheAuthorHeardAbout() async throws {
        let workflow = try await openedWorkflow()
        server.editElsewhere(content: "Web edit")
        _ = await workflow.save(text)

        workflow.overwriteOnNextSave(revision: 2)
        server.editElsewhere(content: "Another web edit")
        guard case .conflict = await workflow.save(text) else {
            Issue.record("Expected the third version to conflict as well")
            return
        }
        workflow.overwriteOnNextSave(revision: 3)
        guard case .success = await workflow.save(text) else {
            Issue.record("Expected the overwrite to succeed")
            return
        }

        #expect(server.drafts["draft-1"]?.text == text)
        #expect(workflow.conflictingRevision == nil)
    }

    @Test func aCopyLeavesTheNewerVersionAloneAndTakesTheImagesAlong() async throws {
        let workflow = try await openedWorkflow()
        server.editElsewhere(content: "Web edit")
        let withImages = ArticleDraftText(
            title: "Title",
            content: "![a](hp-medium:medium-1) ![b](hp-medium:medium-2) ![a](hp-medium:medium-1)",
            tags: []
        )
        _ = await workflow.save(withImages)

        let copy = await workflow.saveCopy(withImages)

        guard case let .success(draft) = copy.response else {
            Issue.record("Expected the copy to be saved")
            return
        }
        #expect(draft.id == "draft-2")
        #expect(copy.hasAllImages)
        #expect(server.attachments == ["medium-1", "medium-2"].map { [$0, draft.uuid] })
        #expect(server.drafts["draft-1"]?.text.content == "Web edit")
        #expect(workflow.identity.id == "draft-2")
    }

    @Test func aFailedCopyKeepsTheOriginalIdentity() async throws {
        let workflow = try await openedWorkflow()
        let identity = workflow.identity
        server.error = URLError(.notConnectedToInternet)

        let copy = await workflow.saveCopy(text)

        guard case .failure = copy.response else {
            Issue.record("Expected the copy to fail")
            return
        }
        #expect(workflow.identity == identity)
    }

    @Test func repeatingALostCopyFindsTheFirstCopy() async throws {
        let workflow = try await openedWorkflow()
        server.editElsewhere(content: "Web edit")
        server.losesNextAnswer = true
        guard case .failure = await workflow.saveCopy(text).response else {
            Issue.record("Expected the lost answer to be reported")
            return
        }
        #expect(workflow.identity.id == "draft-1")
        #expect(server.drafts.count == 2)

        // The pending copy is part of what a recovery file keeps.
        let restored = ArticleDraftWorkflow(services: server.services)
        restored.restore(workflow.identity)
        guard case let .success(copy) = await restored.saveCopy(text).response else {
            Issue.record("Expected the copy to be found")
            return
        }
        #expect(copy.id == "draft-2")
        #expect(server.drafts.count == 2)
        #expect(server.drafts["draft-1"]?.text.content == "Web edit")
    }

    @Test func aLostCopyThatWasEditedElsewhereIsLeftAlone() async throws {
        let workflow = try await openedWorkflow()
        server.losesNextAnswer = true
        _ = await workflow.saveCopy(text)
        server.editElsewhere(content: "Edited copy", id: "draft-2")

        guard case let .success(copy) = await workflow.saveCopy(text).response else {
            Issue.record("Expected a copy of its own")
            return
        }
        #expect(copy.id == "draft-3")
        #expect(server.drafts["draft-2"]?.text.content == "Edited copy")
        #expect(server.drafts["draft-1"]?.text.content == "Original")
    }

    @Test func anOwnSaveWhoseAnswerGotLostIsNoConflict() async throws {
        let workflow = try await openedWorkflow()
        server.losesNextAnswer = true
        _ = await workflow.save(text)
        let edited = ArticleDraftText(title: "Title", content: "Body, continued", tags: ["swift"])

        guard case .success = await workflow.save(edited) else {
            Issue.record("Expected the editor to recognize its own save")
            return
        }

        #expect(server.drafts["draft-1"]?.text == edited)
        #expect(workflow.conflictingRevision == nil)
    }

    @Test func aMissingDraftAndAFailedLoadAreNotAnEmptyEditor() async throws {
        let workflow = ArticleDraftWorkflow(services: server.services)
        #expect(try await workflow.load(id: "missing") == nil)

        server.error = URLError(.timedOut)
        await #expect(throws: URLError.self) {
            try await workflow.load(id: "draft-1")
        }
        #expect(!workflow.hasStoredDraft)
    }

    @Test func theImagesOfAStoredDraftAreKnownToThePreview() async throws {
        let content = "![a](hp-medium:medium-1)"
        server.drafts["draft-1"] = ArticleRemoteDraft(
            saved: ArticleSavedDraft(id: "draft-1", uuid: "uuid-1", revision: 1),
            text: ArticleDraftText(title: "", content: content, tags: []),
            contentHTML: #"<p><img alt="a" src="https://media.example/1.webp"></p>"#
        )
        let workflow = ArticleDraftWorkflow(services: server.services)

        _ = try await workflow.load(id: "draft-1")
        #expect(workflow.mediumURLs.html(fromMarkdown: content).contains(#"src="https://media.example/1.webp""#))

        // A restored editor knows them without asking the server.
        let restored = ArticleDraftWorkflow(services: server.services)
        restored.restore(workflow.identity, mediumURLs: workflow.mediumURLs)
        #expect(restored.mediumURLs == workflow.mediumURLs)
    }

    @Test func aRestoredIdentityKeepsItsOldRevision() async throws {
        let interrupted = try await openedWorkflow()
        server.editElsewhere(content: "Web edit")
        let workflow = ArticleDraftWorkflow(services: server.services)
        _ = try await workflow.load(id: "draft-1")

        workflow.restore(interrupted.identity)

        guard case .conflict = await workflow.save(text) else {
            Issue.record("Restored text must not overwrite the newer version")
            return
        }
    }

    @Test func aLostPublishAnswerIsNotReportedAsAFailure() async {
        let workflow = ArticleDraftWorkflow(services: server.services)
        let draft = ArticleSavedDraft(id: "draft-1", uuid: "uuid", revision: 1)
        server.error = URLError(.timedOut)

        guard case let .failure(message) = await workflow.publish(draft, snapshot: snapshot) else {
            Issue.record("Expected a message")
            return
        }
        #expect(message == NSLocalizedString("article.publishUnconfirmed", comment: ""))
    }

    private var snapshot: ArticleEditorSnapshot {
        ArticleEditorSnapshot(
            title: text.title,
            content: text.content,
            tags: text.tags,
            slug: "title",
            language: "en",
            allowLlmTranslation: true,
            pendingPhotos: [],
            publishedMediumIDs: []
        )
    }

    private func openedWorkflow() async throws -> ArticleDraftWorkflow {
        server.drafts["draft-1"] = ArticleRemoteDraft(
            saved: ArticleSavedDraft(id: "draft-1", uuid: "uuid-1", revision: 1),
            text: ArticleDraftText(title: "Title", content: "Original", tags: [])
        )
        let workflow = ArticleDraftWorkflow(services: server.services)
        _ = try await workflow.load(id: "draft-1")
        return workflow
    }
}

struct ArticleSlugTests {
    @Test func aCustomSlugSurvivesTitleChanges() {
        var slug = ArticleSlug()
        slug.titleDidChange("Hello World")
        #expect(slug.value == "hello-world")

        slug.edit("my-own")
        slug.titleDidChange("Another Title")
        #expect(slug.value == "my-own")

        slug.edit("")
        slug.titleDidChange("Third Title")
        #expect(slug.value == "third-title")
    }

    @Test func writingBackTheSameValueIsNoEdit() {
        var slug = ArticleSlug()
        slug.titleDidChange("Hello")
        slug.edit("hello")
        slug.titleDidChange("Changed")
        #expect(slug.value == "changed")
    }
}

/// Follows the server's revision rules for drafts.
@MainActor
private final class DraftServer {
    var drafts: [String: ArticleRemoteDraft] = [:]
    var error: (any Error)?
    /// Carries out the next save but drops the answer.
    var losesNextAnswer = false
    /// Drops the next save before it reaches the server, without telling.
    var losesNextRequest = false
    var findError: (any Error)?
    private(set) var saves: [ArticleDraftIdentity] = []
    private(set) var publishedRevisions: [Int] = []
    private(set) var attachments: [[String]] = []

    var services: ArticleDraftServices {
        ArticleDraftServices(
            load: { id in
                if let error = self.error { throw error }
                return self.drafts[id]
            },
            find: { uuid in
                if let error = self.findError { throw error }
                return self.drafts.values.first { $0.saved.uuid == uuid }
            },
            save: { try self.save($0, $1) },
            publish: { draft, _ in
                if let error = self.error { throw error }
                self.publishedRevisions.append(draft.revision)
                self.drafts[draft.id] = nil
                if self.losesNextAnswer {
                    self.losesNextAnswer = false
                    throw URLError(.networkConnectionLost)
                }
                return .published
            },
            attachMedium: { mediumID, _, draftUUID in
                self.attachments.append([mediumID, draftUUID])
            },
            publishedMediumURLs: { _, _ in ArticleMediumURLs() }
        )
    }

    func editElsewhere(content: String, id: String = "draft-1") {
        guard let draft = drafts[id] else { return }
        store(
            ArticleDraftText(title: draft.text.title, content: content, tags: draft.text.tags),
            id: id,
            uuid: draft.saved.uuid,
            revision: draft.saved.revision + 1
        )
    }

    private func save(
        _ text: ArticleDraftText,
        _ identity: ArticleDraftIdentity
    ) throws -> ArticleDraftSaveOutcome {
        if let error { throw error }
        saves.append(identity)
        if losesNextRequest {
            losesNextRequest = false
            throw URLError(.timedOut)
        }
        let existing = drafts.values.first { $0.saved.id == identity.id || $0.saved.uuid == identity.uuid }
        if let existing, let revision = identity.revision, revision != existing.saved.revision {
            return .conflict(currentRevision: existing.saved.revision)
        }
        let saved = store(
            text,
            id: existing?.saved.id ?? "draft-\(drafts.count + 1)",
            uuid: existing?.saved.uuid ?? identity.uuid,
            revision: (existing?.saved.revision ?? 0) + 1
        )
        if losesNextAnswer {
            losesNextAnswer = false
            throw URLError(.networkConnectionLost)
        }
        return .saved(saved)
    }

    @discardableResult
    private func store(_ text: ArticleDraftText, id: String, uuid: String, revision: Int) -> ArticleSavedDraft {
        let saved = ArticleSavedDraft(id: id, uuid: uuid, revision: revision)
        drafts[id] = ArticleRemoteDraft(saved: saved, text: text)
        return saved
    }
}
