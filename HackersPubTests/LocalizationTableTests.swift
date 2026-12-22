import Foundation
@testable import HackersPub
import Testing

struct LocalizationTableTests {
    private static let languages = ["en", "ko"]
    private static let pluralKeys: Set<String> = [
        "news.opinions.count",
        "fontPicker.fontsCount",
        "compose.photos.error.loadFailedCount",
        "compose.photos.error.limitOmittedCount",
        "profile.followers.count",
        "notifications.message.invitationsGranted",
        "notifications.message.invitationsGranted.byActor",
        "poll.voters.count",
        "poll.votes.count"
    ]

    @Test func bothLanguagesShipTheSameKeys() throws {
        let english = try strings("en")
        let korean = try strings("ko")

        #expect(!english.isEmpty)
        #expect(Set(english.keys).symmetricDifference(korean.keys).isEmpty)
    }

    @Test func everyKeyTakesTheSameFormatArgumentsInBothLanguages() throws {
        let english = try strings("en")
        let korean = try strings("ko")

        for (key, value) in english {
            let translation = try #require(korean[key], "missing Korean value for \(key)")
            #expect(specifiers(in: value) == specifiers(in: translation), "\(key)")
        }
    }

    @Test func noValueSpellsAnEllipsisWithThreeDots() throws {
        for language in Self.languages {
            let plurals = try stringsDictionary(language).values.flatMap { forms(of: $0) }
            for value in try Array(strings(language).values) + plurals {
                #expect(!value.contains("..."), "\(language): \(value)")
            }
        }
    }

    @Test func pluralEntriesExistInBothLanguagesAndMatchTheStringsTable() throws {
        for language in Self.languages {
            let table = try strings(language)
            let plurals = try stringsDictionary(language)
            #expect(Set(plurals.keys) == Self.pluralKeys, "\(language)")

            for (key, entry) in plurals {
                let value = try #require(table[key], "\(language): \(key)")
                let expected = specifiers(in: value)
                for form in forms(of: entry) {
                    #expect(specifiers(in: form) == expected, "\(language): \(key)")
                }
            }
        }
    }

    /// Call sites still format the localized string with String(format:).
    @Test func existingFormatCallsPickThePluralForm() throws {
        let english = try bundle("en")
        let korean = try bundle("ko")
        let expected: [(String, Int, String, String)] = [
            ("news.opinions.count", 1, "1 opinion", "의견 1개"),
            ("news.opinions.count", 2, "2 opinions", "의견 2개"),
            ("fontPicker.fontsCount", 1, "1 font", "글꼴 1개"),
            (
                "compose.photos.error.loadFailedCount", 1,
                "Failed to load 1 photo.", "1장의 사진을 불러오지 못했습니다."
            ),
            ("profile.followers.count", 1, "1 follower", "팔로워 1명"),
            ("notifications.message.invitationsGranted", 1, "You received 1 invitation", "초대장 1장을 받았습니다")
        ]

        for (key, count, englishText, koreanText) in expected {
            let englishFormat = english.localizedString(forKey: key, value: nil, table: nil)
            let koreanFormat = korean.localizedString(forKey: key, value: nil, table: nil)
            #expect(String(format: englishFormat, count) == englishText)
            #expect(String(format: koreanFormat, count) == koreanText)
        }
    }

    @Test func pluralFormsFollowTheCountAfterAName() throws {
        let key = "notifications.message.invitationsGranted.byActor"
        let english = try bundle("en").localizedString(forKey: key, value: nil, table: nil)
        let korean = try bundle("ko").localizedString(forKey: key, value: nil, table: nil)

        #expect(String(format: english, "Bob", 1) == "Bob gave you 1 invitation")
        #expect(String(format: english, "Bob", 3) == "Bob gave you 3 invitations")
        #expect(String(format: korean, "Bob", 3) == "Bob님이 초대장 3장을 보냈습니다")
    }

    @Test func pluralHelperFormatsInTheAppLanguage() throws {
        let language = try #require(Bundle.main.preferredLocalizations.first)
        let expected = language == "ko" ? "의견 1개" : "1 opinion"

        #expect(L10nPlural.string("news.opinions.count", 1) == expected)
    }

    @Test func infoPlistTextIsLocalizedInBothLanguages() throws {
        let english = try table("InfoPlist", "strings", "en")
        let korean = try table("InfoPlist", "strings", "ko")

        #expect(Set(english.keys) == Set(korean.keys))
        #expect(korean["CFBundleDisplayName"] as? String == "해커스펍")
        #expect(english["NSPhotoLibraryAddUsageDescription"] != nil)
    }

    private func bundle(_ language: String) throws -> Bundle {
        let url = try #require(Bundle.main.url(forResource: language, withExtension: "lproj"))
        return try #require(Bundle(url: url))
    }

    private func table(_ name: String, _ type: String, _ language: String) throws -> [String: Any] {
        let url = try #require(try bundle(language).url(forResource: name, withExtension: type))
        return try #require(NSDictionary(contentsOf: url) as? [String: Any])
    }

    private func strings(_ language: String) throws -> [String: String] {
        try #require(try table("Localizable", "strings", language) as? [String: String])
    }

    private func stringsDictionary(_ language: String) throws -> [String: [String: Any]] {
        try #require(try table("Localizable", "stringsdict", language) as? [String: [String: Any]])
    }

    /// Each plural form inside the sentence that uses it.
    private func forms(of entry: [String: Any]) -> [String] {
        let variable = entry["count"] as? [String: String] ?? [:]
        let sentence = entry["NSStringLocalizedFormatKey"] as? String ?? ""
        return ["zero", "one", "two", "few", "many", "other"].compactMap { variable[$0] }.map { form in
            sentence.replacing(/%(\d+\$)?#@count@/) { match in
                form.replacing("%d", with: "%\(match.1 ?? "")d")
            }
        }
    }

    /// Argument conversions keyed by argument position, so reordered positional
    /// specifiers compare equal to their source order.
    private func specifiers(in value: String) -> [Int: String] {
        var result: [Int: String] = [:]
        var next = 1
        for match in value.replacing("%%", with: "").matches(of: /%(?:(\d+)\$)?(@|ld|lld|d|f)/) {
            let position = match.output.1.flatMap { Int($0) } ?? next
            result[position] = String(match.output.2)
            next += 1
        }
        return result
    }
}
