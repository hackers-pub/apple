import Foundation

struct SafariExtensionSettings: Equatable, Codable, Sendable {
    enum Mode: String, CaseIterable, Codable, Sendable, Identifiable {
        case banner
        case auto
        case manual

        var id: String {
            rawValue
        }
    }

    var mode: Mode
    var disabledHosts: [String]
    var excludeHackersPubFromAutoOpen: Bool

    static let `default` = Self(
        mode: .banner,
        disabledHosts: [],
        excludeHackersPubFromAutoOpen: true
    )

    init(
        mode: Mode = .banner,
        disabledHosts: [String] = [],
        excludeHackersPubFromAutoOpen: Bool = true
    ) {
        self.mode = mode
        self.disabledHosts = Self.normalizedHosts(disabledHosts)
        self.excludeHackersPubFromAutoOpen = excludeHackersPubFromAutoOpen
    }

    init(dictionary: [String: Any]) {
        let rawMode = dictionary["mode"] as? String
        let mode = rawMode.flatMap(Mode.init(rawValue:)) ?? Self.default.mode
        let rawHosts = dictionary["disabledHosts"] as? [String] ?? []
        let exclude = (dictionary["excludeHackersPubFromAutoOpen"] as? Bool)
            ?? Self.default.excludeHackersPubFromAutoOpen
        self.init(
            mode: mode,
            disabledHosts: rawHosts,
            excludeHackersPubFromAutoOpen: exclude
        )
    }

    var dictionaryRepresentation: [String: Any] {
        [
            "mode": mode.rawValue,
            "disabledHosts": disabledHosts,
            "excludeHackersPubFromAutoOpen": excludeHackersPubFromAutoOpen
        ]
    }

    static func normalizedHost(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return nil }
        return trimmed
    }

    static func normalizedHosts(_ hosts: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for host in hosts {
            guard let normalized = normalizedHost(host), seen.insert(normalized).inserted else {
                continue
            }
            result.append(normalized)
        }
        return result.sorted()
    }
}

final class SafariExtensionSettingsStore: @unchecked Sendable {
    static let appGroupIdentifier = "group.pub.hackers.HackersPub"
    static let storageKey = "safariExtension.settings.v1"

    static let shared = SafariExtensionSettingsStore(
        userDefaults: UserDefaults(suiteName: appGroupIdentifier) ?? .standard
    )

    private let userDefaults: UserDefaults

    init(userDefaults: UserDefaults) {
        self.userDefaults = userDefaults
    }

    func load() -> SafariExtensionSettings {
        guard let data = userDefaults.data(forKey: Self.storageKey),
              let decoded = try? JSONDecoder().decode(SafariExtensionSettings.self, from: data)
        else {
            return .default
        }
        return SafariExtensionSettings(
            mode: decoded.mode,
            disabledHosts: decoded.disabledHosts,
            excludeHackersPubFromAutoOpen: decoded.excludeHackersPubFromAutoOpen
        )
    }

    @discardableResult
    func save(_ settings: SafariExtensionSettings) -> SafariExtensionSettings {
        let normalized = SafariExtensionSettings(
            mode: settings.mode,
            disabledHosts: settings.disabledHosts,
            excludeHackersPubFromAutoOpen: settings.excludeHackersPubFromAutoOpen
        )
        if let data = try? JSONEncoder().encode(normalized) {
            userDefaults.set(data, forKey: Self.storageKey)
        }
        return normalized
    }
}
