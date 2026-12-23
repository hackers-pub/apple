import Foundation
import Observation

@Observable
@MainActor
final class SearchRecentStore {
    /// Older versions kept everyone's searches here.
    private static let sharedKey = "recentSearches"
    private static let maximumSearches = 10

    private let defaults: UserDefaults
    /// `nil` while someone is signed in and it is not known who. Those searches are not kept, because
    /// a guest would see them later.
    private var key: String?

    private(set) var searches: [String] = []

    /// - Parameter accountID: `nil` for a guest.
    init(defaults: UserDefaults = .standard, accountID: String? = nil) {
        self.defaults = defaults
        key = Self.key(forAccount: accountID)
        // Nobody can tell whose searches these are.
        defaults.removeObject(forKey: Self.sharedKey)
        load()
    }

    func showSearches(ofAccount accountID: String?, isSignedIn: Bool) {
        let key = accountID == nil && isSignedIn ? nil : Self.key(forAccount: accountID)
        guard key != self.key else { return }
        self.key = key
        load()
    }

    /// Call when a session ends. Without a known account, its searches were kept as a guest's.
    static func purge(accountID: String?, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key(forAccount: accountID))
    }

    private static func key(forAccount accountID: String?) -> String {
        accountID.map { "\(sharedKey).account.\($0)" } ?? "\(sharedKey).guest"
    }

    private func load() {
        #if DEBUG
            if UITestLaunchConfiguration.seedsRecentSearch {
                searches = ["UI test recent search"]
                return
            }
            if UITestLaunchConfiguration.resetsSearchState {
                searches = []
                return
            }
        #endif
        let storedData = key.flatMap(defaults.data(forKey:)) ?? Data()
        let storedSearches = (try? JSONDecoder().decode([String].self, from: storedData)) ?? []
        searches = Self.canonicalized(storedSearches)
    }

    func record(_ rawQuery: String) {
        let query = Self.normalized(rawQuery)
        guard !query.isEmpty else { return }

        searches.removeAll { $0.caseInsensitiveCompare(query) == .orderedSame }
        searches.insert(query, at: 0)
        searches = Array(searches.prefix(Self.maximumSearches))
        persist()
    }

    func delete(_ rawQuery: String) {
        let query = Self.normalized(rawQuery)
        guard !query.isEmpty else { return }

        let updatedSearches = searches.filter { $0.caseInsensitiveCompare(query) != .orderedSame }
        guard updatedSearches.count != searches.count else { return }
        searches = updatedSearches
        persist()
    }

    func clear() {
        guard !searches.isEmpty else { return }
        searches = []
        if let key { defaults.removeObject(forKey: key) }
    }

    private func persist() {
        guard let key, let data = try? JSONEncoder().encode(searches) else { return }
        defaults.set(data, forKey: key)
    }

    private static func canonicalized(_ rawSearches: [String]) -> [String] {
        var searches: [String] = []
        for rawQuery in rawSearches {
            let query = normalized(rawQuery)
            guard !query.isEmpty else { continue }
            guard !searches.contains(where: { $0.caseInsensitiveCompare(query) == .orderedSame }) else { continue }
            searches.append(query)
        }
        return Array(searches.prefix(maximumSearches))
    }

    private static func normalized(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
