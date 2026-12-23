import Foundation
@testable import HackersPub
import Testing

struct RecoveryDraftStoreTests {
    private struct Note: Codable, Equatable {
        let text: String
    }

    private let rootURL = URL.temporaryDirectory.appending(component: "recovery-\(UUID().uuidString)")
    private let key = RecoveryDraftKey(accountID: "account-a", context: .newArticle)
    private let claim = RecoveryDraftClaim()

    /// What an editor finds after the app was started again.
    private func leftover(for key: RecoveryDraftKey) async -> RecoveryDraft<Note>? {
        await RecoveryDraftStore(rootURL: rootURL).open(Note.self, for: key).draft
    }

    @Test func contentAndImagesSurviveANewStore() async {
        let image = UUID()
        let draft = RecoveryDraft(content: Note(text: "Hello"), images: [image: Data([1, 2, 3])])

        await RecoveryDraftStore(rootURL: rootURL).save(draft, for: key, claim: claim)

        #expect(await leftover(for: key) == draft)
    }

    @Test func accountsAndPlacesAreSeparate() async {
        let store = RecoveryDraftStore(rootURL: rootURL)
        let keys = [
            key,
            RecoveryDraftKey(accountID: "account-b", context: .newArticle),
            RecoveryDraftKey(accountID: "account-a", context: .articleDraft(id: "1")),
            RecoveryDraftKey(accountID: "account-a", context: .note(replyTo: "1", quoting: nil, seed: "")),
            RecoveryDraftKey(accountID: "account-a", context: .note(replyTo: nil, quoting: "1", seed: "")),
            RecoveryDraftKey(accountID: "account-a", context: .note(replyTo: nil, quoting: nil, seed: "1"))
        ]
        for (index, key) in keys.enumerated() {
            await store.save(RecoveryDraft(content: Note(text: "\(index)")), for: key, claim: claim)
        }

        for (index, key) in keys.enumerated() {
            #expect(await leftover(for: key)?.content == Note(text: "\(index)"))
        }
    }

    @Test func everyOpenEditorHasItsOwnFile() async {
        let store = RecoveryDraftStore(rootURL: rootURL)
        let first = await store.open(Note.self, for: key)
        await store.save(RecoveryDraft(content: Note(text: "first")), for: key, claim: first.claim)
        let second = await store.open(Note.self, for: key)
        #expect(second.draft == nil)
        await store.save(RecoveryDraft(content: Note(text: "second")), for: key, claim: second.claim)
        await store.remove(key, claim: second.claim)

        #expect(await leftover(for: key)?.content == Note(text: "first"))
        withExtendedLifetime(first) {}
    }

    @Test func aFileIsOfferedOnceItsEditorIsGoneAndOnlyToOne() async {
        let store = RecoveryDraftStore(rootURL: rootURL)
        do {
            let closed = await store.open(Note.self, for: key)
            await store.save(RecoveryDraft(content: Note(text: "left")), for: key, claim: closed.claim)
        }

        let first = await store.open(Note.self, for: key)
        let second = await store.open(Note.self, for: key)

        #expect(first.draft?.content == Note(text: "left"))
        #expect(second.draft == nil)
        withExtendedLifetime(first) {}
        withExtendedLifetime(second) {}
    }

    @Test func purgeDeletesOneAccountOnly() async {
        let store = RecoveryDraftStore(rootURL: rootURL)
        let other = RecoveryDraftKey(accountID: "account-b", context: .newArticle)
        await store.save(RecoveryDraft(content: Note(text: "a"), images: [UUID(): Data([1])]), for: key, claim: claim)
        await store.save(RecoveryDraft(content: Note(text: "b")), for: other, claim: claim)

        await store.purge(accountID: "account-a")

        #expect(await leftover(for: key) == nil)
        #expect(await leftover(for: other)?.content == Note(text: "b"))
        #expect(files().count == 1)
    }

    @Test func removedImagesAndDraftsLeaveNoFiles() async {
        let store = RecoveryDraftStore(rootURL: rootURL)
        let (kept, removed) = (UUID(), UUID())
        await store.save(
            RecoveryDraft(content: Note(text: "x"), images: [kept: Data([1]), removed: Data([2])]),
            for: key,
            claim: claim
        )
        await store.save(RecoveryDraft(content: Note(text: "x"), images: [kept: Data([1])]), for: key, claim: claim)
        #expect(Set(files().map(\.lastPathComponent)) == ["draft.json", kept.uuidString])

        await store.remove(key, claim: claim)
        #expect(files().isEmpty)
    }

    @Test func pathsRevealNeitherAccountNorContext() async {
        let store = RecoveryDraftStore(rootURL: rootURL)
        let key = RecoveryDraftKey(
            accountID: "account-a",
            context: .note(replyTo: nil, quoting: nil, seed: "private words")
        )
        await store.save(RecoveryDraft(content: Note(text: "x")), for: key, claim: claim)

        #expect(files().count == 1)
        #expect(files().allSatisfy { !$0.path.contains("account-a") && !$0.path.contains("private") })
    }

    @Test func filesAreProtectedAndNotBackedUp() async throws {
        #expect(RecoveryDraftStore.writingOptions.contains(.completeFileProtectionUnlessOpen))
        await RecoveryDraftStore(rootURL: rootURL).save(RecoveryDraft(content: Note(text: "x")), for: key, claim: claim)

        #expect(try rootURL.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #if !targetEnvironment(simulator)
            // The simulator has no data protection to read back.
            let file = try #require(files().first)
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            #expect(attributes[.protectionKey] as? FileProtectionType == .completeUnlessOpen)
        #endif
    }

    @Test func unreadableContentIsDeleted() async throws {
        let store = RecoveryDraftStore(rootURL: rootURL)
        await store.save(RecoveryDraft(content: Note(text: "x"), images: [UUID(): Data([1])]), for: key, claim: claim)
        let file = try #require(files().first { $0.lastPathComponent == "draft.json" })
        try Data("{".utf8).write(to: file)

        #expect(await leftover(for: key) == nil)
        #expect(files().isEmpty)
    }

    @MainActor
    @Test func autosaveWaitsForAPauseInTyping() async throws {
        let store = RecoveryDraftStore(rootURL: rootURL)
        let autosaver = RecoveryDraftAutosaver<Note>(
            store: store,
            delay: .milliseconds(20),
            isAccountCurrent: { _ in true }
        )
        #expect(await autosaver.open(key) == nil)
        var evaluated: [String] = []

        for text in ["H", "He", "Hello"] {
            autosaver.schedule {
                evaluated.append(text)
                return RecoveryDraft(content: Note(text: text))
            }
        }
        while evaluated.isEmpty {
            try await Task.sleep(for: .milliseconds(5))
        }
        await autosaver.waitUntilIdle()

        #expect(evaluated == ["Hello"])
        #expect(await leftover(for: key)?.content == Note(text: "Hello"))
    }

    private func files() -> [URL] {
        let enumerator = FileManager.default.enumerator(at: rootURL, includingPropertiesForKeys: [.isRegularFileKey])
        return (enumerator?.allObjects as? [URL] ?? []).filter {
            (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }
    }
}
