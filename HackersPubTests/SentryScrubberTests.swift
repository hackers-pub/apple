import Foundation
@testable import HackersPub
import SentrySwift
import Testing

struct SentryScrubberTests {
    private static let token = "3f2c1a9e-7b64-4d0f-9a51-0c8d2e6b7f13"

    @Test(arguments: [
        ("https://hackers.pub/graphql", "https://hackers.pub/graphql"),
        ("https://hackers.pub", "https://hackers.pub"),
        ("https://hackers.pub/sign/in/\(token)?code=A1B2C3", "https://hackers.pub/[removed]"),
        ("https://hackers.pub/@alice/2026/private-title", "https://hackers.pub/[removed]"),
        ("https://hackers.pub.evil.example/graphql?token=\(token)", "https://[other]"),
        ("https://bucket.s3.example/upload?X-Amz-Signature=abc", "https://[other]"),
        ("hackerspub://verify?token=\(token)&code=A1B2C3", "hackerspub:[removed]"),
        ("file:///var/mobile/Containers/Data/draft.json", "file:[removed]"),
        ("not a url", "[url]")
    ])
    func urlsLoseTheirPathsAndQueries(url: String, expected: String) {
        #expect(SentryScrubber.scrub(url: url, origin: .production) == expected)
    }

    @Test(arguments: [
        "Open https://hackers.pub/sign/in/\(token)?code=A1B2C3 failed",
        "hackerspub://verify?token=\(token)&code=A1B2C3",
        "Authorization: Bearer \(token)",
        "authorization: bearer abc.A1B2C3.def",
        "mutation RevokeSessionMutation session \(token)",
        #"{"operationName":"RevokeSessionMutation","variables":{"sessionId":"\#(token)"}}"#,
        #"{"operationName":"CreateNoteMutation","variables":{"content":"a \"secret\" text","media":[{"alt":"secret"}]}}"#,
        #"variables: ["content": "secret", "language": "en"]"#,
        #"{"variables":{"content":"cut off secret"#,
        "alice.secret+tag@mail.example.com and @secret@remote.example",
        "code=A1B2C3&sessionId=A1B2C3",
        "node QWNjb3VudDo4YTY4ZDMwNS01NGExLTRkMTctYjdjZC03MzQyOGQ4ZmE5NDc="
    ])
    func textLosesWhatIsPrivate(text: String) {
        let scrubbed = SentryScrubber.scrub(text: text)

        for secret in [Self.token, "A1B2C3", "secret", "alice", "QWNjb3Vud", "remote.example"] {
            #expect(!scrubbed.contains(secret), "\(scrubbed)")
        }
    }

    @Test(arguments: [
        "HTTP Client Error with status code: 500",
        "Fatal error: Index out of range",
        "-[UIView setFrame:]: unrecognized selector sent to instance 0x600003f1c2d0",
        "Error Domain=NSURLErrorDomain Code=-1009",
        "_TtGC7SwiftUI19UIHostingControllerGVS_15ModifiedContentVS_7AnyViewVS_12RootModifier__"
    ])
    func usefulTextStays(text: String) {
        #expect(SentryScrubber.scrub(text: text) == text)
    }

    @Test func aRequestBreadcrumbKeepsOnlyItsOutline() {
        let crumb = Breadcrumb(level: .info, category: "http")
        let values: [String: Any] = [
            "url": "https://hackers.pub/sign/in/\(Self.token)",
            "http.query": "code=A1B2C3",
            "http.fragment": "secret",
            "graphql_operation_name": "ViewerQuery",
            "method": "GET",
            "status_code": 200
        ]
        for (key, value) in values { crumb.setData(value: value, key: key) }

        let scrubbed = SentryScrubber.scrub(breadcrumb: crumb)

        #expect(scrubbed.data as? [String: AnyHashable] == [
            "url": "https://hackers.pub/[removed]", "method": "GET", "status_code": 200
        ])
    }

    /// The SDK reads the titles of screens and buttons, such as an article's or a person's name.
    @Test func interfaceBreadcrumbsLoseTheirTitles() {
        let crumb = Breadcrumb(level: .info, category: "ui.lifecycle")
        crumb.message = "Opened \"secret\""
        crumb.setData(value: "UIHostingController", key: "screen")
        crumb.setData(value: "My secret article", key: "title")
        crumb.setData(value: "post.secret", key: "accessibilityIdentifier")

        let scrubbed = SentryScrubber.scrub(breadcrumb: crumb)

        #expect(scrubbed.data as? [String: String] == ["screen": "UIHostingController"])
        #expect(scrubbed.message == "Opened \"…\"")
    }

    @Test func anEventKeepsNoPrivateData() throws {
        let event = Event(level: .error)
        let user = User(userId: Self.token)
        user.email = "secret@example.com"
        user.username = "secret"
        user.ipAddress = "192.0.2.1"
        event.user = user
        event.message = SentryMessage(formatted: "Failed for secret@example.com")
        event.extra = ["body": "secret"]
        let exception = Exception(value: "Bad input \"secret\"", type: "NSInvalidArgumentException")
        event.exceptions = [exception]
        let request = SentryRequest()
        request.url = "https://hackers.pub/sign/in/secret"
        request.method = "POST"
        request.queryString = "code=secret"
        request.fragment = "secret"
        request.cookies = "session=secret"
        request.headers = ["X-Private": "secret"]
        event.request = request
        event.context = ["response": ["status_code": 500, "headers": ["Location": "secret"]]]
        let crumb = Breadcrumb(level: .info, category: "http")
        crumb.setData(value: "secret", key: "http.query")
        event.breadcrumbs = [crumb]

        let scrubbed = SentryScrubber.scrub(event: event)

        let text = String(describing: scrubbed.serialize())
        #expect(!text.contains("secret"), "\(text)")
        #expect(!text.contains("192.0.2.1"))
        #expect(scrubbed.user?.userId == Self.token)
        #expect(scrubbed.request?.method == "POST")
        #expect(scrubbed.context?["response"]?["status_code"] as? Int == 500)
        #expect(scrubbed.exceptions?.first?.type == "NSInvalidArgumentException")
    }

    @Test func aSpanLosesTheAddress() throws {
        let transaction = SentrySDK.startTransaction(name: "Home", operation: "ui.load")
        let span = transaction.startChild(
            operation: "http.client",
            description: "GET https://hackers.pub/sign/in/\(Self.token)"
        )
        span.setData(value: "https://remote.example/secret", key: "url")
        span.setData(value: "code=secret", key: "http.query")

        let scrubbed = SentryScrubber.scrub(span: span)

        #expect(!String(describing: scrubbed.data).contains("secret"))
        #expect(scrubbed.spanDescription?.contains(Self.token) != true)
    }
}

struct SentryConfigurationTests {
    private func options(recordsReplay: Bool = false) -> Options {
        let options = Options()
        SentryConfiguration.apply(
            to: options,
            dsn: "https://key@example.invalid/1",
            gitCommit: nil,
            recordsReplay: recordsReplay,
            origin: .production
        )
        return options
    }

    @Test func everyOutgoingItemIsScrubbed() throws {
        let options = options()
        let crumb = Breadcrumb(level: .info, category: "ui.lifecycle")
        crumb.setData(value: "secret", key: "title")
        let event = Event(level: .error)
        event.extra = ["body": "secret"]

        let beforeBreadcrumb = try #require(options.beforeBreadcrumb)
        let beforeSend = try #require(options.beforeSend)
        let sentCrumb = try #require(beforeBreadcrumb(crumb))
        let sentEvent = try #require(beforeSend(event))
        #expect(sentCrumb.data?["title"] == nil)
        #expect(sentEvent.extra == nil)
        #expect(options.beforeSendSpan != nil)
        #expect(!options.sendDefaultPii)
        #expect(!options.enableGraphQLOperationTracking)
    }

    @Test(arguments: [(true, Float(1)), (false, Float(0))])
    func onlyChosenLaunchesRecordTheScreen(recordsReplay: Bool, rate: Float) {
        let replay = options(recordsReplay: recordsReplay).sessionReplay
        #expect(replay.onErrorSampleRate == rate)
        #expect(replay.sessionSampleRate == 0)
        #expect(replay.maskAllText)
        #expect(replay.maskAllImages)
    }

    @Test(arguments: [
        ("https://hackers.pub/graphql", true),
        ("https://hackers.pub", true),
        ("https://hackers.pub.evil.example/", false),
        ("https://evil.example/?u=https://hackers.pub/", false),
        ("https://remote.example/avatar.png", false)
    ])
    func onlyOurServerReceivesTraceHeaders(url: String, matches: Bool) throws {
        let targets = options().tracePropagationTargets
        #expect(targets.count == 1)
        let target = try #require(targets.first as? NSRegularExpression)
        let range = NSRange(url.startIndex..., in: url)
        #expect((target.firstMatch(in: url, range: range) != nil) == matches)
    }
}
