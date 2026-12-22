import Foundation

/// Keeps the signed-in account's identity between launches, tied to the session it was read with, so
/// that one account is never shown with another account's session.
@MainActor
struct AccountIdentityStore {
    private struct Record: Codable {
        let identity: CachedAccountIdentity
        let tokenFingerprint: String
    }

    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults = .standard, key: String = "auth.accountIdentity.v1") {
        self.defaults = defaults
        self.key = key
    }

    func identity(tokenFingerprint: String?) -> CachedAccountIdentity? {
        guard let record, record.tokenFingerprint == tokenFingerprint else { return nil }
        return record.identity
    }

    func save(_ identity: CachedAccountIdentity, token: String) {
        guard let fingerprint = SessionInvalidationMarker.fingerprint(for: token),
              let data = try? JSONEncoder().encode(Record(identity: identity, tokenFingerprint: fingerprint))
        else { return }
        defaults.set(data, forKey: key)
    }

    func remove(tokenFingerprint: String?) {
        guard record?.tokenFingerprint == tokenFingerprint else { return }
        defaults.removeObject(forKey: key)
    }

    private var record: Record? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Record.self, from: $0) }
    }
}

extension CachedAccountIdentity {
    init(_ viewer: HackersPub.ViewerQuery.Data.Viewer) {
        self.init(
            id: viewer.id,
            uuid: viewer.uuid,
            username: viewer.username,
            handle: viewer.handle,
            avatarURL: URL(string: viewer.actor.avatarUrl)
        )
    }
}
