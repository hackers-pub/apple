import Foundation

enum ArticleTranslationLanguages {
    /// The viewer's languages and English, each once. Regions are dropped, except
    /// that Chinese keeps the one that tells its two scripts apart.
    static func suggested(
        preferred: [String] = Locale.preferredLanguages,
        current: Locale = .current,
        excluding articleLanguage: String? = nil
    ) -> [String] {
        var seen: Set<String> = []
        return (preferred + [current.identifier, "en"])
            .compactMap(serverLanguage)
            .filter { language in
                seen.insert(language).inserted && !(articleLanguage.map { matches($0, language) } ?? false)
            }
    }

    /// Whether both tags mean the same language in the same script, which is how
    /// the server tells translations apart.
    static func matches(_ first: String, _ second: String) -> Bool {
        let first = expanded(first)
        let second = expanded(second)
        return first.languageCode != nil && first.languageCode == second.languageCode && first.script == second.script
    }

    private static func serverLanguage(_ identifier: String) -> String? {
        let language = expanded(identifier)
        guard let code = language.languageCode?.identifier.lowercased(), !code.isEmpty else { return nil }
        guard code == "zh" else { return code }
        return language.script?.identifier == "Hant" ? "zh-TW" : "zh-CN"
    }

    private static func expanded(_ identifier: String) -> Locale.Language {
        Locale.Language(identifier: Locale.Language(identifier: identifier).maximalIdentifier)
    }
}
