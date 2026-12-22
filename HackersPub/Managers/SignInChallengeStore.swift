import Foundation

/// Remembers which sign-in links this device asked for. It stores only fingerprints of their tokens.
@MainActor
struct SignInChallengeStore {
    private struct Challenge: Codable {
        let fingerprint: String
        let requestedAt: Date
    }

    /// The server forgets a challenge after 12 hours.
    private static let lifetime: TimeInterval = 12 * 60 * 60
    private static let key = "auth.requestedChallenges.v1"

    private let defaults: UserDefaults
    private let now: () -> Date

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = { Date() }) {
        self.defaults = defaults
        self.now = now
    }

    func remember(token: String) {
        guard let fingerprint = Self.fingerprint(token) else { return }
        // An earlier link stays usable after a resend.
        save(Array((challenges + [Challenge(fingerprint: fingerprint, requestedAt: now())]).suffix(5)))
    }

    func contains(token: String) -> Bool {
        let fingerprint = Self.fingerprint(token)
        return challenges.contains { $0.fingerprint == fingerprint }
    }

    func clear() {
        defaults.removeObject(forKey: Self.key)
    }

    private var challenges: [Challenge] {
        guard let data = defaults.data(forKey: Self.key),
              let stored = try? JSONDecoder().decode([Challenge].self, from: data)
        else { return [] }
        return stored.filter { (0 ..< Self.lifetime).contains(now().timeIntervalSince($0.requestedAt)) }
    }

    private func save(_ challenges: [Challenge]) {
        guard let data = try? JSONEncoder().encode(challenges) else { return }
        defaults.set(data, forKey: Self.key)
    }

    private static func fingerprint(_ token: String) -> String? {
        SessionInvalidationMarker.fingerprint(for: token.lowercased())
    }
}
