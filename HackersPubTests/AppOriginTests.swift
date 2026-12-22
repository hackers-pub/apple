import Foundation
@testable import HackersPub
import Testing

struct AppOriginTests {
    @Test func aNormalLaunchUsesProduction() {
        #expect(AppOrigin.current == .production)
        #expect(AppOrigin.production.graphQLURL.absoluteString == "https://hackers.pub/graphql")
        #expect(AppOrigin.production.host == "hackers.pub")
        #expect(AppOrigin.production.port == nil)
        #expect(AppOrigin.production.handleHost == "hackers.pub")
    }

    @Test(arguments: [
        ("https://hackers.pub/@alice", true),
        ("HTTPS://HACKERS.PUB:443/@alice", true),
        ("http://hackers.pub/@alice", false),
        ("https://hackers.pub:8443/@alice", false),
        ("https://www.hackers.pub/@alice", false),
        ("https://evilhackers.pub/@alice", false)
    ])
    func containsComparesSchemeHostAndPort(rawURL: String, expected: Bool) throws {
        #expect(try AppOrigin.production.contains(#require(URL(string: rawURL))) == expected)
    }

    @Test func webURLEncodesThePathAndKeepsThePort() {
        #expect(AppOrigin.production.webURL(path: "@제인").absoluteString == "https://hackers.pub/@%EC%A0%9C%EC%9D%B8")
        #expect(AppOrigin.production.webURL(path: "/a b?c%").absoluteString == "https://hackers.pub/a%20b%3Fc%25")
        #expect(AppOrigin.local.webURL(path: "/@bob").absoluteString == "http://localhost:18620/@bob")
    }

    /// The full table of web URLs the production router owns.
    @Test(arguments: [
        ("https://hackers.pub/", true),
        ("https://hackers.pub:443/", true),
        ("https://www.hackers.pub/", true),
        ("https://www.hackers.pub:443/", true),
        ("http://hackers.pub/", true),
        ("http://hackers.pub:80/", true),
        ("http://www.hackers.pub/", true),
        ("https://hackers.pub:80/", false),
        ("http://hackers.pub:443/", false),
        ("https://hackers.pub:8443/", false),
        ("http://www.hackers.pub:8080/", false),
        ("https://hackers.pub:18620/", false),
        ("https://api.hackers.pub/", false),
        ("https://hackers.pub.example/", false),
        ("http://localhost:18620/", false),
        ("ftp://hackers.pub/", false)
    ])
    func productionRouterOwnsTheSameURLsAsBefore(rawURL: String, expected: Bool) throws {
        #expect(try HackersPubURLRouter.isHackersPubWebURL(#require(URL(string: rawURL))) == expected)
    }

    @Test func productionProfileURLsAreUnchanged() {
        #expect(actorProfileURL(handle: "alice")?.absoluteString == "https://hackers.pub/@alice")
        #expect(actorProfileURL(handle: "@bob@remote.example")?.absoluteString
            == "https://hackers.pub/@bob@remote.example")
        #expect(HackersPubURLRouter.normalizedHandleValue("alice") == "alice@hackers.pub")
    }
}

extension AppOrigin {
    static let local = AppOrigin(baseURL: URL(string: "http://localhost:18620")!)
}

#if DEBUG
    /// The same code paths under `-HPOriginOverride http://localhost:18620`.
    struct PortedOriginTests {
        private static let uuid = "019f0000-0000-7000-8000-000000000001"

        private func locally<Value>(_ body: () throws -> Value) rethrows -> Value {
            try E2ELaunchConfiguration.$scopedOverride.withValue(.local(), operation: body)
        }

        @Test(arguments: [
            ("http://localhost:18620/", true),
            ("http://LOCALHOST:18620/", true),
            ("http://localhost/", false),
            ("http://localhost:18621/", false),
            ("https://localhost:18620/", false),
            ("http://www.localhost:18620/", false),
            ("https://hackers.pub/", false),
            ("https://www.hackers.pub/", false)
        ])
        func routerOwnsExactlyTheOverriddenOrigin(rawURL: String, expected: Bool) throws {
            let url = try #require(URL(string: rawURL))
            #expect(locally { HackersPubURLRouter.isHackersPubWebURL(url) } == expected)
        }

        @Test(arguments: [
            ("http://localhost:18620/@alice", "alice@localhost:18620"),
            ("http://localhost:18620/@alice@localhost:18620", "alice@localhost:18620"),
            ("http://localhost:18620/@zoe@remote.example", "zoe@remote.example"),
            ("hackerspub://profile/@alice@localhost:18620", "alice@localhost:18620"),
            ("hackerspub://profile/alice", "alice@localhost:18620"),
            ("hackerspub://@alice@localhost:18620", "alice@localhost:18620"),
            ("hackerspub://@jane@example.com:8443", "jane@example.com")
        ])
        func routerKeepsThePortInLocalHandles(rawURL: String, handle: String) throws {
            let url = try #require(URL(string: rawURL))
            #expect(locally { HackersPubURLRouter.resolve(url) } == .profile(handle: handle))
        }

        @Test func postURLsKeepThePort() throws {
            let web = try #require(URL(string: "http://localhost:18620/@bob/\(Self.uuid)"))
            let custom = try #require(URL(string: "hackerspub://@bob@localhost:18620/\(Self.uuid)"))

            #expect(locally { HackersPubURLRouter.resolve(web) } == .postURL(web.absoluteString))
            #expect(locally { HackersPubURLRouter.resolve(custom) }
                == .postURL("http://localhost:18620/@bob@localhost:18620/\(Self.uuid)"))
        }

        @Test func postResolverParsesPortedURLs() throws {
            let note = try #require(URL(string: "http://localhost:18620/@bob@localhost:18620/\(Self.uuid)"))
            let article = try #require(URL(string: "http://localhost:18620/@bob/2026/hello"))

            let parsedNote = try #require(locally { DeepLinkPostResolver.parsedHandleAndUUID(from: note) })
            let parsedArticle = try #require(locally { DeepLinkPostResolver.parsedArticlePath(from: article) })

            #expect(parsedNote == (handle: "bob@localhost:18620", uuid: Self.uuid))
            #expect(parsedArticle == (handle: "bob", year: "2026", slug: "hello"))
            #expect(DeepLinkPostResolver.parsedHandleAndUUID(from: note) == nil)
        }

        @Test func activityPubResolverResolvesRelativeResultsAgainstTheOverride() async throws {
            #expect(locally { DeepLinkActivityPubResolver.normalizedHackersPubURL(from: "/@bob")?.absoluteString }
                == "http://localhost:18620/@bob")
            #expect(locally { DeepLinkActivityPubResolver.normalizedHackersPubURL(from: "https://hackers.pub/@bob") } == nil)

            let destination = try await E2ELaunchConfiguration.$scopedOverride.withValue(.local()) {
                try await DeepLinkActivityPubResolver.resolve(
                    pageURL: "https://remote.example/@zoe",
                    activityPubURL: nil,
                    dependencies: .init(
                        searchObjectURL: { _ in "/@zoe@remote.example" },
                        resolvePostByHandleAndUUID: { _, _ in nil },
                        resolveArticleByYearAndSlug: { _, _, _ in nil },
                        resolvePostByURL: { _ in nil }
                    )
                )
            }
            #expect(destination == .profile(handle: "zoe@remote.example"))
        }

        @Test func profileURLsKeepThePort() {
            #expect(locally { actorProfileURL(handle: "@alice@localhost:18620")?.absoluteString }
                == "http://localhost:18620/@alice@localhost:18620")
        }
    }

    extension E2ELaunchConfiguration.Override {
        static func local(sessionToken: String? = nil) -> Self {
            Self(origin: .local, sessionToken: sessionToken)
        }
    }
#endif
