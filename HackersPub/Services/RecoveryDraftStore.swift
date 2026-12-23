import CryptoKit
import Foundation
import OSLog

/// What a piece of unsaved writing belongs to: one account and one place in the app.
struct RecoveryDraftKey: Hashable, Sendable {
    enum Context: Hashable, Sendable {
        /// `seed` is the text the composer was opened with, such as a shared link.
        case note(replyTo: String?, quoting: String?, seed: String)
        case newArticle
        case articleDraft(id: String)
        case publishedArticle(id: String)

        fileprivate var components: [String] {
            switch self {
            case let .note(replyTo, quoting, seed): ["note", replyTo ?? "", quoting ?? "", seed]
            case .newArticle: ["newArticle"]
            case let .articleDraft(id): ["articleDraft", id]
            case let .publishedArticle(id): ["publishedArticle", id]
            }
        }
    }

    let accountID: String
    let context: Context
}

/// Unsaved writing with its images. The images have been through
/// `ImagePayloadPolicy.uploadPayload(from:)`, so no location reaches the file system either.
struct RecoveryDraft<Content: Codable & Equatable & Sendable>: Equatable, Sendable {
    var content: Content
    var images: [UUID: Data] = [:]
}

/// The right of one open editor to one recovery file. It ends when the editor lets go of it.
final class RecoveryDraftClaim: Sendable {
    let id: UUID

    init(id: UUID = UUID()) {
        self.id = id
    }
}

/// Keeps unsaved writing in protected files that only exist until it is published, saved or
/// discarded. File names are digests or random, and nothing here logs content.
///
/// Every open editor has a file of its own, so two windows with a new note do not share one.
actor RecoveryDraftStore {
    static let shared = RecoveryDraftStore()

    /// Unreadable while the device is locked, but new files can be written: a note can leave after a
    /// long upload on a locked phone, and what is sent has to be marked before.
    static let writingOptions: Data.WritingOptions = [.atomic, .completeFileProtectionUnlessOpen]

    private struct Envelope<Content: Codable>: Codable {
        let version: Int
        let content: Content
    }

    private static var currentVersion: Int { 1 }
    private static let contentFileName = "draft.json"
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "pub.hackers.HackersPub",
        category: "recovery-draft"
    )

    private struct WeakClaim {
        weak var claim: RecoveryDraftClaim?
    }

    /// Files that belong to an editor for as long as its claim exists.
    private var claims: [UUID: WeakClaim] = [:]
    private let rootURL: URL
    private let fileManager = FileManager.default

    init(rootURL: URL = RecoveryDraftStore.applicationRootURL) {
        self.rootURL = rootURL
    }

    /// Gives a new editor its file. When an earlier editor left one behind that nobody has open, the
    /// editor takes over the newest of those, together with what is in it.
    func open<Content>(
        _: Content.Type,
        for key: RecoveryDraftKey
    ) -> (claim: RecoveryDraftClaim, draft: RecoveryDraft<Content>?) {
        claims = claims.filter { $0.value.claim != nil }
        for id in leftovers(for: key) where claims[id] == nil {
            guard let draft = load(Content.self, from: directoryURL(for: key, id: id)) else { continue }
            return (claim(id), draft)
        }
        return (claim(UUID()), nil)
    }

    func save<Content>(_ draft: RecoveryDraft<Content>, for key: RecoveryDraftKey, claim: RecoveryDraftClaim) {
        let directory = directoryURL(for: key, id: claim.id)
        do {
            try createDirectory(directory)
            // An image never changes under its ID, so an existing file is already right.
            for (id, data) in draft.images {
                let url = directory.appending(component: id.uuidString)
                if !fileManager.fileExists(atPath: url.path) {
                    try data.write(to: url, options: Self.writingOptions)
                }
            }
            let envelope = Envelope(version: Self.currentVersion, content: draft.content)
            try JSONEncoder().encode(envelope)
                .write(to: directory.appending(component: Self.contentFileName), options: Self.writingOptions)

            let expected = Set(draft.images.keys.map(\.uuidString) + [Self.contentFileName])
            for name in try fileManager.contentsOfDirectory(atPath: directory.path) where !expected.contains(name) {
                try fileManager.removeItem(at: directory.appending(component: name))
            }
        } catch {
            log("save", error)
        }
    }

    private func load<Content>(_: Content.Type, from directory: URL) -> RecoveryDraft<Content>? {
        let contentURL = directory.appending(component: Self.contentFileName)
        guard fileManager.fileExists(atPath: contentURL.path) else { return nil }

        let data: Data
        do {
            data = try Data(contentsOf: contentURL)
        } catch {
            log("read", error)
            return nil
        }
        guard let envelope = try? JSONDecoder().decode(Envelope<Content>.self, from: data),
              envelope.version == Self.currentVersion
        else {
            Self.logger.error("Removed an unreadable recovery draft")
            removeItem(at: directory)
            return nil
        }

        var images: [UUID: Data] = [:]
        for name in (try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? [] {
            if let id = UUID(uuidString: name) {
                images[id] = try? Data(contentsOf: directory.appending(component: name))
            }
        }
        return RecoveryDraft(content: envelope.content, images: images)
    }

    func remove(_ key: RecoveryDraftKey, claim: RecoveryDraftClaim) {
        removeItem(at: directoryURL(for: key, id: claim.id))
    }

    /// Deletes everything the account left on this device. Call it after the account is signed out,
    /// so that an open editor cannot save again.
    func purge(accountID: String) {
        removeItem(at: accountURL(accountID))
    }

    // MARK: - Files

    private static var applicationRootURL: URL {
        URL.applicationSupportDirectory.appending(components: "HackersPub", "RecoveryDrafts")
    }

    private func accountURL(_ accountID: String) -> URL {
        rootURL.appending(component: Self.digest([accountID]))
    }

    private func contextURL(for key: RecoveryDraftKey) -> URL {
        accountURL(key.accountID).appending(component: Self.digest(key.context.components))
    }

    private func directoryURL(for key: RecoveryDraftKey, id: UUID) -> URL {
        contextURL(for: key).appending(component: id.uuidString)
    }

    private func claim(_ id: UUID) -> RecoveryDraftClaim {
        let claim = RecoveryDraftClaim(id: id)
        claims[id] = WeakClaim(claim: claim)
        return claim
    }

    /// The files under `key`, newest first.
    private func leftovers(for key: RecoveryDraftKey) -> [UUID] {
        let names = (try? fileManager.contentsOfDirectory(atPath: contextURL(for: key).path)) ?? []
        return names
            .compactMap { name -> (id: UUID, date: Date)? in
                guard let id = UUID(uuidString: name) else { return nil }
                let file = directoryURL(for: key, id: id).appending(component: Self.contentFileName)
                let values = try? file.resourceValues(forKeys: [.contentModificationDateKey])
                return (id, values?.contentModificationDate ?? .distantPast)
            }
            .sorted { $0.date > $1.date }
            .map(\.id)
    }

    private func createDirectory(_ url: URL) throws {
        try fileManager.createDirectory(
            at: url,
            withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.completeUnlessOpen]
        )
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var root = rootURL
        try root.setResourceValues(values)
    }

    private func removeItem(at url: URL) {
        guard fileManager.fileExists(atPath: url.path) else { return }
        do {
            try fileManager.removeItem(at: url)
        } catch {
            log("remove", error)
        }
    }

    private func log(_ operation: StaticString, _ error: any Error) {
        let error = error as NSError
        Self.logger.error(
            "Recovery draft \(operation, privacy: .public) failed: \(error.domain, privacy: .public) \(error.code)"
        )
    }

    private static func digest(_ components: [String]) -> String {
        // The lengths keep different components from joining into the same text.
        let text = components.map { "\($0.utf8.count):\($0)" }.joined()
        return SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
