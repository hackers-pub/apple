import Foundation
@testable import HackersPub
import Testing

struct DeepLinkRouterTests {
    @Test func customSchemePreservesAuthorityUsernameAndHost() throws {
        let url = try #require(URL(string: "hackerspub://@Jane@example.com"))

        #expect(HackersPubURLRouter.resolve(url) == .profile(handle: "Jane@example.com"))
    }

    @Test func customSchemePreservesEncodedAndUnicodeAuthorityHandles() throws {
        let cases: [(String, String)] = [
            ("hackerspub://%40Jane@example.com", "Jane@example.com"),
            ("hackerspub://@제인@example.com", "제인@example.com"),
            ("hackerspub://%40J%C3%A4ne@example.com", "Jäne@example.com"),
            ("hackerspub://%40J%C3%A4ne@例え.テスト", "Jäne@例え.テスト"),
            ("hackerspub://%40Jane@example%2540literal.com", "Jane@example%40literal.com")
        ]

        for (rawURL, expectedHandle) in cases {
            let url = try #require(URL(string: rawURL))

            #expect(
                HackersPubURLRouter.resolve(url) == .profile(handle: expectedHandle),
                "Expected valid profile authority for \(rawURL)"
            )
        }
    }

    @Test func customSchemeExcludesPortFromHandleDomain() throws {
        let url = try #require(URL(string: "hackerspub://%40Jane@example.com:8443"))

        #expect(HackersPubURLRouter.resolve(url) == .profile(handle: "Jane@example.com"))
    }

    @Test func rejectsEncodedHostDelimitersAndControlsWithoutPathFallback() throws {
        let malformedURLs = [
            "hackerspub://%40john@example%40evil.com",
            "hackerspub://%40john@example%40evil.com/tags/swift",
            "hackerspub://%40john@example%3Aevil.com",
            "hackerspub://%40john@example%2Fevil.com",
            "hackerspub://%40john@example%3Fevil.com",
            "hackerspub://%40john@example%23evil.com",
            "hackerspub://%40john@example%5Cevil.com",
            "hackerspub://%40john@example%20evil.com",
            "hackerspub://%40john@example%09evil.com",
            "hackerspub://%40john@example%0Aevil.com",
            "hackerspub://%40john@example%00evil.com"
        ]

        for rawURL in malformedURLs {
            let url = try #require(URL(string: rawURL))
            let components = try #require(
                URLComponents(url: url, resolvingAgainstBaseURL: false)
            )

            #expect(
                CustomSchemeAuthority(components: components) == nil,
                "Expected invalid decoded host for \(rawURL)"
            )
            #expect(
                HackersPubURLRouter.resolve(url) == nil,
                "Expected no path fallback for \(rawURL)"
            )
        }
    }

    @Test func rejectsMalformedCustomSchemeAuthoritiesWithoutPathFallback() throws {
        let malformedURLs = [
            "hackerspub://@example.com",
            "hackerspub://%40@example.com",
            "hackerspub://@@example.com",
            "hackerspub://@john@@example.com",
            "hackerspub://@/tags/swift",
            "hackerspub://%ZZ@example.com"
        ]

        for rawURL in malformedURLs {
            let url = try #require(URL(string: rawURL))

            #expect(
                HackersPubURLRouter.resolve(url) == nil,
                "Expected malformed authority to be rejected for \(rawURL)"
            )
        }
    }

    @Test func decodesPercentEncodedPathSegmentsExactlyOnce() throws {
        let url = try #require(URL(string: "https://hackers.pub/tags/100%2525"))

        #expect(HackersPubURLRouter.resolve(url) == .tagSearch("100%25"))
    }

    @Test func preservesEncodedSlashInsideOnePathSegment() throws {
        let url = try #require(URL(string: "https://hackers.pub/tags/swift%2Fui"))

        #expect(HackersPubURLRouter.resolve(url) == .tagSearch("swift/ui"))
    }

    @Test func preservesLiteralPercentThatIsNotAnEscapeAfterDecoding() throws {
        let url = try #require(URL(string: "https://hackers.pub/tags/%25ZZ"))

        #expect(HackersPubURLRouter.resolve(url) == .tagSearch("%ZZ"))
    }

    @Test func acceptsWWWHostAndNormalizesOnlyStructuralKeywords() throws {
        let url = try #require(URL(string: "https://WWW.HACKERS.PUB/TaGs/MiXeD"))

        #expect(HackersPubURLRouter.resolve(url) == .tagSearch("MiXeD"))
    }

    @Test func acceptsDefaultHTTPSPortForSupportedHosts() throws {
        let urls = try [
            #require(URL(string: "https://hackers.pub/tags/swift")),
            #require(URL(string: "https://hackers.pub:443/tags/swift")),
            #require(URL(string: "https://www.hackers.pub/tags/swift")),
            #require(URL(string: "https://www.hackers.pub:443/tags/swift"))
        ]

        for url in urls {
            #expect(HackersPubURLRouter.resolve(url) == .tagSearch("swift"))
            #expect(HackersPubURLRouter.isHackersPubWebURL(url))
        }
    }

    @Test func rejectsNonstandardHTTPSPortsForSupportedHosts() throws {
        let urls = try [
            #require(URL(string: "https://hackers.pub:444/tags/swift")),
            #require(URL(string: "https://www.hackers.pub:8443/tags/swift"))
        ]

        for url in urls {
            #expect(HackersPubURLRouter.resolve(url) == nil)
            #expect(!HackersPubURLRouter.isHackersPubWebURL(url))
        }
    }

    @Test func acceptsDefaultHTTPPortForSupportedHosts() throws {
        let urls = try [
            #require(URL(string: "http://hackers.pub/tags/swift")),
            #require(URL(string: "http://hackers.pub:80/tags/swift")),
            #require(URL(string: "http://www.hackers.pub/tags/swift")),
            #require(URL(string: "http://www.hackers.pub:80/tags/swift"))
        ]

        for url in urls {
            #expect(HackersPubURLRouter.resolve(url) == .tagSearch("swift"))
            #expect(HackersPubURLRouter.isHackersPubWebURL(url))
        }
    }

    @Test func rejectsNonstandardHTTPPortsForSupportedHosts() throws {
        let urls = try [
            #require(URL(string: "http://hackers.pub:81/tags/swift")),
            #require(URL(string: "http://www.hackers.pub:8080/tags/swift"))
        ]

        for url in urls {
            #expect(HackersPubURLRouter.resolve(url) == nil)
            #expect(!HackersPubURLRouter.isHackersPubWebURL(url))
        }
    }

    @Test func acceptsCustomSchemeCommandsCaseInsensitivelyWithoutChangingPayload() throws {
        let url = try #require(URL(string: "HACKERSPUB://TaGs/MiXeD"))

        #expect(HackersPubURLRouter.resolve(url) == .tagSearch("MiXeD"))
    }

    @Test func rejectsForeignSubdomains() throws {
        let urls = try [
            #require(URL(string: "https://evil.hackers.pub/tags/swift")),
            #require(URL(string: "https://hackers.pub.evil.example/tags/swift")),
            #require(URL(string: "https://www.hackers.pub.evil.example/tags/swift"))
        ]

        for url in urls {
            #expect(HackersPubURLRouter.resolve(url) == nil)
            #expect(!HackersPubURLRouter.isHackersPubWebURL(url))
        }
    }

    @Test func associatedDomainsOnlyClaimOriginsWithDirectAASADeployment() throws {
        let entitlementsURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("HackersPub/HackersPub.entitlements")
        let data = try Data(contentsOf: entitlementsURL)
        let propertyList = try PropertyListSerialization.propertyList(from: data, format: nil)
        let entitlements = try #require(propertyList as? [String: Any])
        let domains = try #require(
            entitlements["com.apple.developer.associated-domains"] as? [String]
        )

        let appLinkDomains = Set(domains.filter { $0.hasPrefix("applinks:") })

        #expect(appLinkDomains == [
            "applinks:hackers.pub",
            "applinks:hackers.pub?mode=developer"
        ])
    }

    @Test func acceptsUppercaseUUIDRouteWithoutChangingItsPayload() throws {
        let id = "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA"
        let url = try #require(URL(string: "https://hackers.pub/news/\(id)"))

        #expect(HackersPubURLRouter.resolve(url) == .newsStory(id: id))
    }

    @Test func customSchemePostURLsEncodeKoreanHandlesAndSlugsOnce() throws {
        let expected = "https://hackers.pub/@%EC%A0%9C%EC%9D%B8@example.com/2026/%ED%95%9C%EA%B8%80-%EA%B8%80"
        let urls = try [
            #require(URL(string: "hackerspub://@제인@example.com/2026/한글-글")),
            #require(URL(string: "hackerspub://%40%EC%A0%9C%EC%9D%B8@example.com/2026/%ED%95%9C%EA%B8%80-%EA%B8%80"))
        ]

        for url in urls {
            let route = HackersPubURLRouter.resolve(url)
            #expect(route == .postURL(expected))
            if case let .postURL(resolvedURL) = route {
                #expect(!resolvedURL.contains("%25"))
            }
        }
    }

    @Test func customSchemePostURLsEncodeSpacesSlashesAndLiteralPercentOnce() throws {
        let cases: [(String, String)] = [
            (
                "hackerspub://@alice@example.com/2026/hello%20world",
                "https://hackers.pub/@alice@example.com/2026/hello%20world"
            ),
            (
                "hackerspub://@alice@example.com/2026/swift%2Fui",
                "https://hackers.pub/@alice@example.com/2026/swift%2Fui"
            ),
            (
                "hackerspub://@alice@example.com/2026/100%25",
                "https://hackers.pub/@alice@example.com/2026/100%25"
            ),
            (
                "hackerspub://@alice@example.com/2026/%25ZZ",
                "https://hackers.pub/@alice@example.com/2026/%25ZZ"
            )
        ]

        for (rawURL, expectedPostURL) in cases {
            let url = try #require(URL(string: rawURL))
            #expect(HackersPubURLRouter.resolve(url) == .postURL(expectedPostURL))
        }
    }

    @Test func customPostRouteRejectsNonWebAndHostlessURLs() throws {
        let rejectedURLs = [
            "hackerspub://post?url=shortcuts://run-shortcut",
            "hackerspub://post?url=javascript:alert(1)",
            "hackerspub://post?url=https:///foo",
            "hackerspub://post?url=http:///foo",
            "hackerspub://post?url=https:foo",
            "hackerspub://post?url=file:///etc/passwd",
            "hackerspub://open?url=hackerspub%3A%2F%2Fpost%3Furl%3Dshortcuts%3A%2F%2Frun"
        ]

        for rawURL in rejectedURLs {
            let url = try #require(URL(string: rawURL))
            #expect(
                HackersPubURLRouter.resolve(url) == nil,
                "Expected rejected post URL for \(rawURL)"
            )
        }
    }

    @Test func customPostRouteAcceptsValidFediverseWebURLs() throws {
        let cases: [(String, String)] = [
            (
                "hackerspub://post?url=https://example.org/@alice/1",
                "https://example.org/@alice/1"
            ),
            (
                "hackerspub://post?url=http://example.org/@alice/1",
                "http://example.org/@alice/1"
            ),
            (
                "hackerspub://post?url=https%3A%2F%2Fexample.org%2F%40alice%2F1",
                "https://example.org/@alice/1"
            )
        ]

        for (rawURL, expectedPostURL) in cases {
            let url = try #require(URL(string: rawURL))
            #expect(HackersPubURLRouter.resolve(url) == .postURL(expectedPostURL))
        }
    }
}
