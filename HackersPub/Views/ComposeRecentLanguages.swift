import Foundation

/// The languages the author picked by hand lately, newest first.
struct ComposeRecentLanguages {
    static let key = "compose.recentLanguages"
    static let maximumCount = 5

    var defaults = UserDefaults.standard

    var codes: [String] {
        defaults.stringArray(forKey: Self.key) ?? []
    }

    func record(_ code: String) {
        let codes = [code] + codes.filter { $0 != code }
        defaults.set(Array(codes.prefix(Self.maximumCount)), forKey: Self.key)
    }
}
