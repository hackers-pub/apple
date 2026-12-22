import Foundation

enum ArticleTranslationLanguages {
    /// The viewer's languages and English, each once and without a region.
    static func suggested(preferred: [String] = Locale.preferredLanguages, current: Locale = .current) -> [String] {
        var seen: Set<String> = []
        return (preferred + [current.language.languageCode?.identifier, "en"].compactMap(\.self))
            .compactMap { identifier in
                identifier.lowercased().split { $0 == "-" || $0 == "_" }.first.map(String.init)
            }
            .filter { seen.insert($0).inserted }
    }
}
