import Foundation
@testable import HackersPub
import Testing

struct ComposeLanguageCatalogTests {
    @Test func languagesAreNamedAndSortedInTheLanguageOfTheApp() throws {
        let english = ComposeLanguageCatalog.languages(in: Locale(identifier: "en"))
        #expect(english.count == ComposeLanguageCatalog.codes.count)
        #expect(english.first?.name == "Abkhazian")
        let korean = try #require(english.first { $0.code == "ko" })
        #expect(korean.name == "Korean")
        #expect(korean.nativeName == "한국어")

        let names = ComposeLanguageCatalog.languages(in: Locale(identifier: "ko")).map(\.name)
        let greek = try #require(names.firstIndex(of: "그리스어"))
        #expect(greek < (try #require(names.firstIndex(of: "한국어"))))
    }

    @Test(arguments: ["kor", "한국", "KO", " korean "])
    func aLanguageIsFoundByEitherNameOrItsCode(query: String) {
        let found = ComposeLanguageCatalog.languages(in: Locale(identifier: "en")).filter { $0.matches(query) }
        #expect(found.contains { $0.code == "ko" })
        #expect(!found.contains { $0.code == "fr" })
    }

    @Test func recentChoicesAreNewestFirstWithoutRepeats() throws {
        let suite = "ComposeLanguageCatalogTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let recents = ComposeRecentLanguages(defaults: defaults)

        for code in ["en", "ko", "ja", "en", "fr", "de", "es"] {
            recents.record(code)
        }

        #expect(recents.codes == ["es", "de", "fr", "en", "ja"])
    }
}
